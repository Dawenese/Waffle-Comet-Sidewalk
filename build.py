"""Bundle the ordered Luau sources without network access or runtime imports."""
import argparse
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
MODULES = (
    "bootstrap", "settings", "panel", "input", "move_learning", "enemy_intel",
    "journal", "damage", "capture", "turn_choice", "chests", "pathfinding",
    "party", "quest", "encounter_guard", "travel", "collection", "pages",
    "farming", "raids", "battle_loop", "overlays", "watchdog", "runtime",
)


def bundle():
    src = ROOT / "src"
    files = [src / (name + ".luau") for name in MODULES]
    if set(files) != set(src.glob("*.luau")) or len(set(files)) != len(files):
        raise SystemExit("Check module list and filenames")
    text = "\n".join(p.read_text(encoding="utf-8").rstrip() for p in files) + "\n"
    version = (ROOT / "version.txt").read_text().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit("Invalid version")
    if not text.startswith("-- Animemon Auto Battle v" + version + "\n") or f'local version="{version}"' not in text:
        raise SystemExit("Update both build labels and version.txt together")
    return text.encode("utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = ROOT / "Animemon.lua"
    data = bundle()
    if args.check:
        if output.read_bytes() != data:
            raise SystemExit("Bundle differs from source. Run python build.py")
    else:
        output.write_bytes(data)
    print(f"Verified {len(MODULES)} modules, {len(data)} bytes")
