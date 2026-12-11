"""从同目录的原始文泉驿 BDF 生成 Godot 可导入的 BMFont 和字形图集。"""

import gzip
import re
import struct
from pathlib import Path
from typing import NamedTuple

from PIL import Image, ImageFilter


SOURCE = Path(__file__).resolve().parent
OUTPUT = SOURCE.parent
FAMILY = "WenQuanYi Bitmap Song"
ATLAS_SIDE = 2048
OUTLINE = 1


class Glyph(NamedTuple):
    codepoint: int
    advance: int
    left: int
    bottom: int
    bitmap: Image.Image


def read_bdf(font: str) -> list[Glyph]:
    glyphs = []
    for entry in font.split("\nSTARTCHAR ")[1:]:
        properties, bitmap = re.split(r"\nBITMAP[ \t]*\n", entry, maxsplit=1)
        fields = (line.split(maxsplit=1) for line in properties.splitlines()[1:])
        values = dict(pair for pair in fields if len(pair) == 2)
        codepoint = int(values["ENCODING"].split()[0])
        if codepoint < 0:
            continue
        advance = int(values["DWIDTH"].split()[0])
        width, height, left, bottom = map(int, values["BBX"].split())
        rows = bitmap.split("ENDCHAR", 1)[0].split()
        if len(rows) != height:
            raise ValueError(f"U+{codepoint:04X} 字形行数与 BBX 不一致")
        image = Image.new("L", (0, 0))
        if width and height:
            # BDF 每行补到整字节，最高位是最左像素。Pillow 的 1 位图像按同一规则解码。
            image = Image.frombytes("1", (width, height), bytes.fromhex("".join(rows))).convert("L")
        glyphs.append(Glyph(codepoint, advance, left, bottom, image))
    return glyphs


def pack_atlases(glyphs: list[Glyph], ascent: int) -> tuple[list[tuple], list[str]]:
    records = []
    pages = []
    blank = Image.new("L", (ATLAS_SIDE, ATLAS_SIDE))
    fill = blank.copy()
    outline = blank.copy()
    x = y = 1
    shelf_height = 0

    def save_atlas():
        name = f"wqy_atlas_{len(pages):02}.png"
        # Godot 的 BMFont 导入器分别读取 A 通道的字形和 R 通道的描边。
        Image.merge("RGBA", (outline, blank, blank, fill)).save(OUTPUT / name, optimize=True)
        pages.append(name)

    # 先排较高字形，让每行空白减到最少。相邻字形留 1 像素透明间隙。
    for glyph in sorted(glyphs, key=lambda item: (-item.bitmap.height, -item.bitmap.width, item.codepoint)):
        bitmap = glyph.bitmap
        if bitmap.getbbox() is None:
            # 空格等空白字形仍要保存原来的进位，透明图集区域可以共用。
            records.append((glyph.codepoint, 0, 0, 0, 0, 0, 0, glyph.advance, 0, 15))
            continue
        width = bitmap.width + OUTLINE * 2
        height = bitmap.height + OUTLINE * 2
        if x + width >= ATLAS_SIDE:
            x, y, shelf_height = 1, y + shelf_height + 1, 0
        if y + height >= ATLAS_SIDE:
            save_atlas()
            fill, outline = blank.copy(), blank.copy()
            x = y = 1
            shelf_height = 0
        padded = Image.new("L", (width, height))
        padded.paste(bitmap, (OUTLINE, OUTLINE))
        fill.paste(padded, (x, y))
        outline.paste(padded.filter(ImageFilter.MaxFilter(OUTLINE * 2 + 1)), (x, y))
        # BDF 的 bottom 相对基线向上。BMFont 的 yoffset 相对行顶向下。
        x_offset = glyph.left - OUTLINE
        y_offset = ascent - glyph.bottom - bitmap.height - OUTLINE
        records.append((glyph.codepoint, x, y, width, height, x_offset, y_offset, glyph.advance, len(pages), 15))
        x += width + 1
        shelf_height = max(shelf_height, height)
    save_atlas()
    return sorted(records), pages


def write_bmfont(font_size: int, ascent: int, descent: int, records: list[tuple], pages: list[str]) -> None:
    def block(kind: int, data: bytes) -> bytes:
        return struct.pack("<BI", kind, len(data)) + data

    # BMFont 二进制 v3，Unicode 字符编码。行高与基线沿用原字体指标。
    info = struct.pack("<hBBH8B", font_size, 0x40, 0, 100, 1, 0, 0, 0, 0, 0, 0, OUTLINE)
    info += FAMILY.encode("ascii") + b"\0"
    common = struct.pack("<HHHHH5B", ascent + descent, ascent, ATLAS_SIDE, ATLAS_SIDE, len(pages), 0, 0, 1, 4, 4)
    filenames = b"".join(name.encode("ascii") + b"\0" for name in pages)
    chars = b"".join(struct.pack("<IHHHHhhhBB", *record) for record in records)
    data = b"BMF\x03" + block(1, info) + block(2, common) + block(3, filenames) + block(4, chars)
    (OUTPUT / "wenquanyi_bitmap_song.fnt").write_bytes(data)


def main() -> None:
    with gzip.open(SOURCE / "wenquanyi_9pt.bdf.gz", "rt", encoding="latin-1") as bdf:
        font = bdf.read()
    header = font.split("\nSTARTCHAR ", 1)[0]
    fields = (line.split(maxsplit=1) for line in header.splitlines())
    properties = dict(pair for pair in fields if len(pair) == 2)
    size = int(properties["PIXEL_SIZE"])
    ascent = int(properties["FONT_ASCENT"])
    descent = int(properties["FONT_DESCENT"])
    glyphs = read_bdf(font)
    if len({glyph.codepoint for glyph in glyphs}) != len(glyphs):
        raise ValueError("BDF 含重复的 Unicode 字形")
    records, pages = pack_atlases(glyphs, ascent)
    write_bmfont(size, ascent, descent, records, pages)
    print(f"{FAMILY}: {len(records)} glyphs, {len(pages)} atlas pages, {size}px native bitmap.")


if __name__ == "__main__":
    main()
