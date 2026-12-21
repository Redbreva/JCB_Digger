#!/usr/bin/env python3
"""
Generates Sources/JCBDiggerCore/JCBDiggerAssets.swift directly from the
byte-exact disassembly exports in /Users/mark/Developer/JCB_Digger_BBC_Disassembly/data/.
Pure Python 3 standard library.
"""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = Path("/Users/mark/Developer/JCB_Digger_BBC_Disassembly/data")
OUT_PATH = ROOT / "Sources" / "JCBDiggerCore" / "JCBDiggerAssets.swift"


def fmt_uint8_list(vals: list[int], indent: str = "        ", per_line: int = 16) -> str:
    lines = []
    for i in range(0, len(vals), per_line):
        chunk = ", ".join(str(v & 0xFF) for v in vals[i : i + per_line])
        lines.append(f"{indent}{chunk},")
    return "\n".join(lines)


def fmt_int_list(vals: list[int], indent: str = "        ", per_line: int = 16) -> str:
    lines = []
    for i in range(0, len(vals), per_line):
        chunk = ", ".join(str(v) for v in vals[i : i + per_line])
        lines.append(f"{indent}{chunk},")
    return "\n".join(lines)


def main() -> None:
    palette = json.loads((DATA_DIR / "palette.json").read_text(encoding="utf-8"))
    sprites = json.loads((DATA_DIR / "sprites.json").read_text(encoding="utf-8"))
    islands = json.loads((DATA_DIR / "islands.json").read_text(encoding="utf-8"))
    audio = json.loads((DATA_DIR / "audio.json").read_text(encoding="utf-8"))

    assert len(sprites) == 39, f"Expected 39 sprites, got {len(sprites)}"
    assert len(islands) == 2, f"Expected 2 islands, got {len(islands)}"

    parts: list[str] = []
    parts.append("""// GENERATED FILE — do not edit by hand.
// Source: /Users/mark/Developer/JCB_Digger_BBC_Disassembly/data/*.json
// Regenerate with: python3 tools/generate_assets.py

import Foundation

public struct SpriteBitmap: Sendable {
    public let id: Int
    public let width: Int
    public let height: Int
    public let pixels: [UInt8] // row-major logical colours 0..15
}

public struct IslandDef: Sendable {
    public let id: Int
    public let width: Int
    public let height: Int
    public let targetClearCount: Int
    public let cells: [UInt8] // row-major 20 x 32 tile IDs (0..5)
}

public struct SFXBlock: Sendable {
    public let id: Int
    public let channel: Int
    public let ampOrEnv: Int
    public let pitch: Int
    public let duration: Int
}

public enum JCBDiggerAssets {
""")

    l2p = palette["logical_to_physical"]
    parts.append(f"    /// MODE 2 logical-to-physical palette (&0D11..&0D20)\n    public static let paletteLogicalToPhysical: [UInt8] = [{', '.join(str(v) for v in l2p)}]\n")

    rgb_entries = ", ".join(f"({r}, {g}, {b})" for r, g, b in palette["physical_rgb"])
    parts.append(f"    /// BBC Micro 8 physical RGB colours\n    public static let physicalRGB: [(UInt8, UInt8, UInt8)] = [{rgb_entries}]\n")

    cycle = palette["level_logical15_cycle"]
    parts.append(f"    /// Per-stage logical-15 colour swap (&0E43..&0E47)\n    public static let levelLogical15Cycle: [UInt8] = [{', '.join(str(v) for v in cycle)}]\n")

    parts.append("\n    /// All 39 column-major decoded MODE 2 sprites, tiles, masks & overlays (IDs 0..38)\n    public static let sprites: [SpriteBitmap] = [\n")
    for sp in sprites:
        flat = [px for row in sp["pixels"] for px in row]
        parts.append(f"        SpriteBitmap(id: {sp['id']}, width: {sp['width']}, height: {sp['height']}, pixels: [\n")
        parts.append(fmt_uint8_list(flat, indent="            ", per_line=24))
        parts.append("\n        ]),\n")
    parts.append("    ]\n")

    parts.append("\n    /// Both wrapping 20 x 32 islands (&1104 and &11E7)\n    public static let islands: [IslandDef] = [\n")
    for isl in islands:
        flat = [c for row in isl["cells"] for c in row]
        parts.append(
            f"        IslandDef(id: {isl['id']}, width: {isl['width']}, height: {isl['height']}, targetClearCount: {isl['target_clear_count']}, cells: [\n"
        )
        parts.append(fmt_uint8_list(flat, indent="            ", per_line=20))
        parts.append("\n        ]),\n")
    parts.append("    ]\n")

    parts.append("\n    /// BASIC ENVELOPE 1..4 from $.JCB\n    public static let basicEnvelopes: [[Int]] = [\n")
    for env in audio["basic_envelopes"]:
        parts.append(f"        [{', '.join(str(v) for v in env)}],\n")
    parts.append("    ]\n")

    t_env = audio["title_envelope_override"]
    parts.append(f"\n    /// Title screen ENVELOPE 1 override (&3C46)\n    public static let titleEnvelopeOverride: [Int] = [{', '.join(str(v) for v in t_env)}]\n")

    parts.append("\n    /// OSWORD 7 sound blocks (&0E5C..&0E8B)\n    public static let sfxBlocks: [SFXBlock] = [\n")
    for blk in audio["sfx_blocks"]:
        parts.append(
            f"        SFXBlock(id: {blk['id']}, channel: {blk['channel']}, ampOrEnv: {blk['amp_or_env']}, pitch: {blk['pitch']}, duration: {blk['duration']}),\n"
        )
    parts.append("    ]\n")

    tune = audio["title_tune_bytes"]
    parts.append("\n    /// 3-channel title tune (&3C54..&3CCB)\n    public static let titleTuneBytes: [UInt8] = [\n")
    parts.append(fmt_uint8_list(tune, indent="        ", per_line=16))
    parts.append("\n    ]\n")
    parts.append("}\n")

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text("".join(parts), encoding="utf-8")
    print(f"Wrote {OUT_PATH} ({OUT_PATH.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
