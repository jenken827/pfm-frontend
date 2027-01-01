#!/usr/bin/env python3
"""从品牌图标生成 HarmonyOS NEXT 需要的分层图标资源。

来源：assets/images/logo-white.png（带透明留白的整图标）。
输出（AppScope 与 entry 各一份）：
  background.png   1024x1024，满幅不透明，作为分层图标背景层
  foreground.png   1024x1024，透明底前景层，图形缩进中央 682px 安全区
  layered_image.json  分层图标的资源描述（app.json5 / module.json5 引用它）
  app_icon.png     1024x1024，满幅不透明单层图（兼容/上架检测的兜底图）
  startIcon.png    144x144，启动页图标（仅 entry）

依赖 Pillow。用法（frontend/ 目录）：bash dev.sh icon
"""

from __future__ import annotations

from collections import Counter
from pathlib import Path

from PIL import Image

FRONTEND = Path(__file__).resolve().parents[1]
SOURCE = FRONTEND / "assets" / "images" / "logo-white.png"
OHOS = FRONTEND / "ohos"

CANVAS = 1024
SAFE_ZONE = 682
EDGE_MARGIN = 100
START_ICON = 144
LAYERED_IMAGE = """{
  "layered-image": {
    "background": "$media:background",
    "foreground": "$media:foreground"
  }
}
"""


def dominant_opaque_color(image: Image.Image) -> tuple[int, int, int]:
    """取不透明像素里出现最多的颜色，作为品牌底色。"""
    pixels = image.load()
    width, height = image.size
    counts: Counter[tuple[int, int, int]] = Counter()
    for y in range(0, height, 2):
        for x in range(0, width, 2):
            r, g, b, a = pixels[x, y]
            if a == 255:
                counts[(r, g, b)] += 1
    if not counts:
        raise SystemExit("error: logo-white.png 没有不透明像素")
    return counts.most_common(1)[0][0]


def foreground_layer(icon: Image.Image, background: tuple[int, int, int]) -> Image.Image:
    """从整图标里剥离纯色底板，得到透明底的白色前景（保持原始位置与比例）。

    整图标 = 纯色底板 + 白色图形（含抗锯齿边缘与浅灰描边）。按与底色的
    接近程度反解 alpha：p = a*255 + (1-a)*bg。图标外圈 100px 只可能是
    底板的抗锯齿边，直接排除，避免把底板边缘的浅蓝当成前景。
    """
    width, height = icon.size
    pixels = icon.load()
    alpha = Image.new("L", (width, height), 0)
    out = alpha.load()
    bg_r, bg_g, bg_b = background
    denominator = (255 - bg_r, 255 - bg_g, 255 - bg_b)

    for y in range(EDGE_MARGIN, height - EDGE_MARGIN):
        for x in range(EDGE_MARGIN, width - EDGE_MARGIN):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            blend = (
                (r - bg_r) / max(denominator[0], 1)
                + (g - bg_g) / max(denominator[1], 1)
                + (b - bg_b) / max(denominator[2], 1)
            ) / 3
            blend = min(1.0, max(0.0, blend))
            out[x, y] = round(blend * a)

    glyph = Image.new("RGBA", (width, height), (255, 255, 255, 0))
    glyph.putalpha(alpha)
    return glyph


def fit_safe_zone(glyph: Image.Image) -> Image.Image:
    """把前景图形缩进分层图标要求的中央安全区并居中。"""
    bbox = glyph.getchannel("A").point(lambda value: 255 if value > 5 else 0).getbbox()
    if bbox is None:
        raise SystemExit("error: 没有从 logo-white.png 中提取到前景图形")
    cropped = glyph.crop(bbox)
    scale = min(1.0, SAFE_ZONE / max(cropped.size))
    if scale < 1.0:
        cropped = cropped.resize(
            (max(1, round(cropped.width * scale)), max(1, round(cropped.height * scale))),
            Image.LANCZOS,
        )
    layer = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    layer.alpha_composite(
        cropped,
        ((CANVAS - cropped.width) // 2, (CANVAS - cropped.height) // 2),
    )
    return layer


def write_media_dir(directory: Path, background: Image.Image, foreground: Image.Image) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    background.save(directory / "background.png", optimize=True)
    foreground.save(directory / "foreground.png", optimize=True)
    (directory / "layered_image.json").write_text(LAYERED_IMAGE, encoding="utf-8")


def main() -> None:
    source = Image.open(SOURCE).convert("RGBA")
    bbox = source.getchannel("A").getbbox()
    if bbox is None:
        raise SystemExit("error: logo-white.png 是全透明的")
    tile = source.crop(bbox).resize((CANVAS, CANVAS), Image.LANCZOS)

    background_color = dominant_opaque_color(tile)
    glyph = foreground_layer(tile, background_color)
    foreground = fit_safe_zone(glyph)
    background = Image.new("RGBA", (CANVAS, CANVAS), background_color + (255,))
    # 单层兜底图与商店上传图保持整图标原始比例；分层前景才需要缩进安全区。
    single_layer = Image.alpha_composite(background, glyph).convert("RGB")

    app_scope = OHOS / "AppScope" / "resources" / "base" / "media"
    entry = OHOS / "entry" / "src" / "main" / "resources" / "base" / "media"
    write_media_dir(app_scope, background.convert("RGB"), foreground)
    single_layer.save(app_scope / "app_icon.png", optimize=True)
    write_media_dir(entry, background.convert("RGB"), foreground)
    tile.resize((START_ICON, START_ICON), Image.LANCZOS).save(
        entry / "startIcon.png", optimize=True
    )

    legacy_icon = entry / "icon.png"
    if legacy_icon.exists():
        legacy_icon.unlink()

    print(f"  HarmonyOS 图标：底色 #{background_color[0]:02X}{background_color[1]:02X}{background_color[2]:02X}")
    print(f"  {app_scope.relative_to(FRONTEND)}/{{background,foreground,app_icon}}.png")
    print(f"  {entry.relative_to(FRONTEND)}/{{background,foreground,startIcon}}.png")


if __name__ == "__main__":
    main()
