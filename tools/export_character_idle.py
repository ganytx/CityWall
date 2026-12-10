"""Export existing character animations without repainting or retiming them.

From the project root:
    python tools/export_character_idle.py [--back | --walk {front,back} | --use {front,back}]
Requires Pillow. Supports the project's normal, opaque, RGBA Aseprite layers.
Format: https://github.com/aseprite/aseprite/blob/main/docs/ase-file-specs.md
"""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
import zlib
from pathlib import Path

from PIL import Image, ImageDraw, ImageSequence

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets/characters/player"
PREVIEWS = ROOT / "docs/previews"
PREVIEW_SCALE = 6


def read_aseprite(path: Path) -> tuple[list[Image.Image], list[int], list[dict]]:
    data = path.read_bytes()
    size, magic, count, width, height, depth = struct.unpack_from("<I5H", data)
    if size != len(data) or magic != 0xA5E0 or depth != 32:
        raise ValueError(f"Expected a complete RGBA Aseprite file: {path}")
    layers, frames, durations, tags, linked = [], [], [], [], {}
    position = 128
    for frame_index in range(count):
        length, frame_magic, old_count, duration = struct.unpack_from("<I3H", data, position)
        chunk_count = struct.unpack_from("<I", data, position + 12)[0] or old_count
        if frame_magic != 0xF1FA or duration <= 0:
            raise ValueError("Invalid frame header or duration")
        cursor, cels = position + 16, []
        for _ in range(chunk_count):
            chunk_length, kind = struct.unpack_from("<IH", data, cursor)
            if chunk_length < 6 or cursor + chunk_length > position + length:
                raise ValueError("Invalid chunk boundary")
            body = data[cursor + 6 : cursor + chunk_length]
            if kind == 0x2004:
                flags, layer_type, level, _, _, blend = struct.unpack_from("<6H", body)
                if layer_type != 0 or level != 0 or blend != 0 or body[12] != 255:
                    raise ValueError("Export this layer structure with Aseprite instead")
                layers.append(flags)
            elif kind == 0x2005:
                layer, x, y, opacity, cel_type, z_index = struct.unpack_from("<HhhBHh", body)
                if opacity != 255 or z_index != 0:
                    raise ValueError("Unsupported cel opacity or Z index")
                if cel_type in (0, 2):
                    cel_width, cel_height = struct.unpack_from("<HH", body, 16)
                    pixels = zlib.decompress(body[20:]) if cel_type == 2 else body[20:]
                    if len(pixels) != cel_width * cel_height * 4:
                        raise ValueError("Incorrect cel pixel count")
                    cel = Image.frombytes("RGBA", (cel_width, cel_height), pixels)
                elif cel_type == 1:
                    linked_frame = struct.unpack_from("<H", body, 16)[0]
                    cel = linked[(linked_frame, layer)]
                else:
                    raise ValueError("Tilemap cels require the native Aseprite exporter")
                if x < 0 or y < 0 or x + cel.width > width or y + cel.height > height:
                    raise ValueError("Cel extends outside the canvas")
                linked[(frame_index, layer)] = cel
                cels.append((layer, x, y, cel))
            elif kind == 0x2018:
                tag_count = struct.unpack_from("<H", body)[0]
                offset = 10
                for _ in range(tag_count):
                    start, end, direction, repeat = struct.unpack_from("<HHBH", body, offset)
                    offset += 17
                    name_length = struct.unpack_from("<H", body, offset)[0]
                    offset += 2
                    name = body[offset : offset + name_length].decode("utf-8")
                    offset += name_length
                    if direction != 0:
                        raise ValueError("This exporter expects forward animation tags")
                    tag = {"name": name, "from": start, "to": end, "direction": "forward"}
                    if repeat:
                        tag["repeat"] = repeat
                    tags.append(tag)
            elif kind in (0x2006, 0x2023):
                raise ValueError("Unsupported precise cel or tileset; use Aseprite export")
            cursor += chunk_length
        if cursor != position + length:
            raise ValueError("Frame length does not match its chunks")
        image = Image.new("RGBA", (width, height))
        for layer, x, y, cel in sorted(cels, key=lambda entry: entry[0]):
            if layers[layer] & 1:
                image.alpha_composite(cel, (x, y))
        frames.append(image)
        durations.append(duration)
        position += length
    if position != len(data) or not frames:
        raise ValueError("Unexpected file end or empty animation")
    return frames, durations, tags


def gif_durations(durations: list[int]) -> list[int]:
    # GIF stores centiseconds. Round accumulated boundaries to avoid timing drift.
    result, elapsed, previous = [], 0, 0
    for duration in durations:
        elapsed += duration
        boundary = ((elapsed + 5) // 10) * 10
        if boundary <= previous:
            raise ValueError("Frame is too short for GIF preview")
        result.append(boundary - previous)
        previous = boundary
    return result


def export_idle(back: bool = False) -> None:
    if back:
        export_animation(
            "character_idle_back", "character_back", "frames/back", "Idle",
            "Back view reconstructed from the user's screenshot, with breathing and no independent hair sway.",
            fixed_from_y=46,
        )
    else:
        export_animation(
            "character_idle", "character", "frames", "Idle",
            "Based on citywall-character-front-idle.aseprite, including the user's atlas edits to blink frames 4–6. Original frame timings preserved.",
            fixed_from_y=36,
        )


def export_animation(
    asset_name: str,
    reference_name: str,
    frame_dir: str,
    tag: str,
    provenance: str,
    *,
    fixed_from_y: int | None = None,
    loop: bool = True,
) -> None:
    source = ASSETS / f"source/{asset_name}.aseprite"
    reference = ASSETS / f"source/{reference_name}.aseprite"
    frames, durations, tags = read_aseprite(source)
    width, height = frames[0].size
    expected_tag = {"name": tag, "from": 0, "to": len(frames) - 1, "direction": "forward"}
    if not loop:
        expected_tag["repeat"] = 1
    if tags != [expected_tag]:
        raise ValueError(f"Expected one {tag} tag covering the entire animation")
    if fixed_from_y is not None:
        stills, _, _ = read_aseprite(reference)
        if frames[0].tobytes() != stills[0].tobytes():
            raise ValueError("First idle frame no longer matches the reference character")
        fixed_region = (0, fixed_from_y, width, height)
        standing_pixels = frames[0].crop(fixed_region).tobytes()
        if any(frame.crop(fixed_region).tobytes() != standing_pixels for frame in frames):
            raise ValueError("Idle lower body moved; inspect the source before export")
    colors = sorted({color for frame in frames for color in frame.get_flattened_data() if color[3]})
    if len(colors) > 255 or any(color[3] != 255 for color in colors):
        raise ValueError("Lossless GIF preview requires <=255 fully opaque colors")
    color_indexes = {color: index + 1 for index, color in enumerate(colors)}
    palette = [0, 0, 0] + [channel for color in colors for channel in color[:3]]
    palette += [0] * (768 - len(palette))
    (ASSETS / frame_dir).mkdir(parents=True, exist_ok=True)
    PREVIEWS.mkdir(parents=True, exist_ok=True)
    atlas = Image.new("RGBA", (width * len(frames), height))
    records, preview_frames = [], []
    for index, frame in enumerate(frames):
        filename = f"{frame_dir}/{tag.lower()}_{index:02}.png"
        frame.save(ASSETS / filename)
        atlas.paste(frame, (index * width, 0))
        records.append({"filename": filename,
                        "frame": {"x": index * width, "y": 0, "w": width, "h": height},
                        "rotated": False, "trimmed": False,
                        "spriteSourceSize": {"x": 0, "y": 0, "w": width, "h": height},
                        "sourceSize": {"w": width, "h": height}, "duration": durations[index]})
        indexed = Image.new("P", (width, height))
        indexed.putpalette(palette)
        indexed.putdata([color_indexes[color] if color[3] else 0 for color in frame.get_flattened_data()])
        indexed.info["transparency"] = 0
        preview_frames.append(indexed.resize((width * PREVIEW_SCALE, height * PREVIEW_SCALE), Image.Resampling.NEAREST))
    atlas.save(ASSETS / f"{asset_name}.png")
    rounded = gif_durations(durations)
    gif_path = PREVIEWS / f"{asset_name}.gif"
    loop_options = {"loop": 0} if loop else {}
    preview_frames[0].save(
        gif_path, save_all=True, append_images=preview_frames[1:], duration=rounded,
        transparency=0, disposal=2, optimize=False, **loop_options,
    )
    # GIF encoders may merge adjacent identical cels into a single hold.
    with Image.open(gif_path) as gif:
        preview_durations = [frame.info["duration"] for frame in ImageSequence.Iterator(gif)]
    metadata = {"frames": records, "meta": {
        "image": f"{asset_name}.png", "format": "RGBA8888",
        "size": {"w": atlas.width, "h": atlas.height}, "scale": "1",
        "frameTags": tags, "duration_ms": sum(durations),
        "source": source.relative_to(ASSETS).as_posix(),
        "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
        "reference": reference.relative_to(ASSETS).as_posix(),
        "reference_sha256": hashlib.sha256(reference.read_bytes()).hexdigest(),
        "provenance": provenance,
        "preview_scale": PREVIEW_SCALE, "gif_durations_ms": preview_durations}}
    if not loop:
        metadata["meta"]["loop"] = False
    (ASSETS / f"{asset_name}.json").write_text(json.dumps(metadata, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    tile_width = width * 4
    sheet = Image.new("RGB", (tile_width * len(frames), height * 4 + 24), (38, 43, 52))
    draw = ImageDraw.Draw(sheet)
    for index, frame in enumerate(frames):
        zoom = frame.resize((tile_width, height * 4), Image.Resampling.NEAREST)
        sheet.paste(zoom, (index * tile_width, 24), zoom)
        draw.text((index * tile_width + 4, 5), f"{index + 1}: {durations[index]} ms", fill="white")
    sheet.save(PREVIEWS / f"{asset_name}_frames.png")
    print(f"Exported {len(frames)} frames, {width}x{height}, {sum(durations)} ms, {len(colors)} opaque colors.")
    print("Current source pixels and native durations exported unchanged; source files were not modified by export.")


def export_walk(view: str) -> None:
    reference = "character" if view == "front" else "character_back"
    export_animation(
        f"character_walk_{view}", reference, f"frames/walk_{view}", "Walk",
        f"Converted from the user's {view} walk sheet, left to right, on its original pixel grid.",
    )


def export_use(view: str) -> None:
    reference = "character" if view == "front" else "character_back"
    export_animation(
        f"character_use_{view}", reference, f"frames/use_{view}", "Use",
        f"Converted from the user's {view} use action sheet, left to right, on its original pixel grid.",
        loop=False,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--back", action="store_true", help="export the back-facing idle")
    selection.add_argument("--walk", choices=("front", "back"), help="export the chosen walk cycle")
    selection.add_argument("--use", choices=("front", "back"), help="export the chosen one-shot use animation")
    args = parser.parse_args()
    if args.use:
        export_use(args.use)
    elif args.walk:
        export_walk(args.walk)
    else:
        export_idle(back=args.back)
