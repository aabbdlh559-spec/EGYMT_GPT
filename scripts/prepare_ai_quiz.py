#!/usr/bin/env python3
"""Fetch and unpack the pinned EGYMT AI Quiz Flutter package before Flutter builds."""
from pathlib import Path
from urllib.request import urlopen
from zipfile import ZipFile
from io import BytesIO

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "packages" / "egymt_ai_quiz"
ARCHIVE_URL = (
    "https://raw.githubusercontent.com/aabbdlh559-spec/Gema_ai/"
    "2e0dc64ba3f3ff8416b63106343f91e96cfa7340/EGYMT_AI_Quiz_v3.zip"
)
if (DEST / "pubspec.yaml").is_file() and (DEST / "lib" / "egymt_ai_quiz.dart").is_file():
    print("EGYMT AI Quiz package already prepared.")
    raise SystemExit(0)

print("Downloading the pinned EGYMT AI Quiz source archive...")
with urlopen(ARCHIVE_URL, timeout=60) as response:
    data = response.read()

with ZipFile(BytesIO(data)) as archive:
    prefix = "EGYMT_AI_Quiz_v3_source/EGYMT_AI_Quiz_v3/flutter/egymt_ai_quiz/"
    members = [item for item in archive.infolist() if item.filename.startswith(prefix)]
    if not members:
        raise RuntimeError("The expected Flutter package was not found in the source archive.")
    for item in members:
        relative = item.filename[len(prefix):]
        if not relative or item.is_dir():
            continue
        target = (DEST / relative).resolve()
        if DEST.resolve() not in target.parents:
            raise RuntimeError("Unsafe path in source archive.")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(archive.read(item))

if not (DEST / "pubspec.yaml").is_file() or not (DEST / "lib" / "egymt_ai_quiz.dart").is_file():
    raise RuntimeError("Package extraction did not produce the required Flutter files.")
print("EGYMT AI Quiz package prepared successfully.")
