"""Check the external studio scripts without generating speech or uploading any data."""
import argparse
import csv
import re
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--bundle", type=Path, help="also compare the exported iPhone app to the final source MP3s")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
source = (root / "EleRun/CoachMoment.swift").read_text()
english, spanish = source.split("private var spanishMessage: String")
messages = dict(re.findall(r'case \.(\w+): "([^"]+)"', english))
translations = dict(re.findall(r'case \.(\w+): "([^"]+)"', spanish))
if messages.keys() != translations.keys():
    raise SystemExit("Spanish coach transcript keys differ from the English scripts.")
voices = {"sarah", "james", "pedro", "olivia", "alice", "roger", "olivia_es", "pedro_es"}
openings = {"easeBack"} | {f"jogs{count}" for count in range(1, 9)}
recordings = root / "EleRun/Resources/Voice"
seen = set()
by_language = {}
if len(messages) != 12:
    raise SystemExit("Check CoachMoment definitions against the recording script.")
for group, prefix, keys in [("Moments", "moment", messages), ("Openings", "opening", openings)]:
    script = root / f"scripts/EleRun-Coach-{group}.csv"
    expected = {f"{voice}_{prefix}_{key}.mp3" for voice in voices for key in keys}
    with script.open(encoding="utf-8-sig", newline="") as file:
        for row in csv.DictReader(file):
            voice, language, name, line = (row[key] for key in ("Voice", "Language", "Filename", "Line"))
            if name not in expected or not name.startswith(f"{voice}_{prefix}_") or not line.strip():
                raise SystemExit(f"Unexpected, repeated or empty line in {script.name} for {name}.")
            if language != ("Spanish" if voice.endswith("_es") else "English"):
                raise SystemExit(f"Wrong language for {name}.")
            key = name[len(voice + "_" + prefix + "_"):-4]
            transcripts = translations if language == "Spanish" else messages
            if prefix == "moment" and line != transcripts[key]:
                raise SystemExit(f"Spoken and displayed text differ for {name}.")
            if by_language.setdefault((language, prefix, key), line) != line:
                raise SystemExit(f"Script differs between coaches for {name}.")
            seen.add(name)
            expected.remove(name)
    if expected:
        raise SystemExit(f"Missing script rows in {script.name} for {sorted(expected)}.")


def check_files(folders, compare):
    found = {}
    for folder in folders:
        for path in folder.glob("*.mp3"):
            name = path.name
            if "_opening_" not in name and "_moment_" not in name:
                continue
            if name in found or name not in seen:
                raise SystemExit(f"Unexpected or duplicate recording {path}")
            if not path.is_file() or not path.stat().st_size:
                raise SystemExit(f"Empty or unreadable recording {path}")
            if compare and path.read_bytes() != (recordings / name).read_bytes():
                raise SystemExit(f"Exported recording differs from the final MP3 for {name}")
            found[name] = path
    missing = seen - found.keys()
    if missing:
        raise SystemExit(f"Missing {len(missing)} recordings, starting with {sorted(missing)[0]}")
    if len({path.read_bytes() for path in found.values()}) != len(seen):
        raise SystemExit("Two different script entries have identical audio files.")


check_files([recordings], False)
print(f"Verified {len(seen)} scripts and final recordings for {len(voices)} voices.")
if args.bundle:
    check_files([args.bundle, args.bundle / "Voice", args.bundle / "Resources/Voice"], True)
    print(f"All {len(seen)} personalized MP3s match the originals in the exported iPhone app.")
