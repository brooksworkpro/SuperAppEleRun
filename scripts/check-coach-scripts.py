"""Check the external studio scripts without generating speech or uploading any data."""
import csv
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "EleRun/CoachMoment.swift").read_text()
messages = dict(re.findall(r'case \.(\w+): "([^"]+)"', source))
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
            if prefix == "moment" and language == "English" and line != messages[key]:
                raise SystemExit(f"Spoken and displayed text differ for {name}.")
            if by_language.setdefault((language, prefix, key), line) != line:
                raise SystemExit(f"Script differs between coaches for {name}.")
            seen.add(name)
            expected.remove(name)
    if expected:
        raise SystemExit(f"Missing script rows in {script.name} for {sorted(expected)}.")
available = {p.name for p in recordings.glob("*.mp3") if "_opening_" in p.name or "_moment_" in p.name}
if available - seen:
    raise SystemExit(f"Unlisted recordings {sorted(available - seen)}.")
print(f"Verified {len(seen)} script entries for {len(voices)} voices. "
      f"{len(available)} files present, {len(seen - available)} awaiting recording.")
