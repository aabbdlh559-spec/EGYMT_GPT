#!/usr/bin/env python3
"""Unpack the vendored, pinned EGYMT AI Quiz Flutter package."""
import base64
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "packages" / "EGYMT_AI_Quiz_v3.zip.base64"
DEST = ROOT / "packages" / "egymt_ai_quiz"
PREFIX = "EGYMT_AI_Quiz_v3_source/EGYMT_AI_Quiz_v3/flutter/egymt_ai_quiz/"

if (DEST / "pubspec.yaml").is_file() and (DEST / "lib" / "egymt_ai_quiz.dart").is_file():
    print("EGYMT AI Quiz package already prepared.")
    raise SystemExit(0)

if not SOURCE.is_file():
    raise FileNotFoundError(f"Vendored source archive missing: {SOURCE}")

encoded_archive = "".join(SOURCE.read_text(encoding="ascii").split())
archive_bytes = base64.b64decode(encoded_archive, validate=True)
with ZipFile(BytesIO(archive_bytes)) as archive:
    members = [item for item in archive.infolist() if item.filename.startswith(PREFIX)]
    if not members:
        raise RuntimeError("Expected Flutter package directory not found in vendored archive.")
    for item in members:
        relative = item.filename[len(PREFIX):]
        if not relative or item.is_dir():
            continue
        target = (DEST / relative).resolve()
        if DEST.resolve() not in target.parents:
            raise RuntimeError("Unsafe path in source archive.")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(archive.read(item))

if not (DEST / "pubspec.yaml").is_file() or not (DEST / "lib" / "egymt_ai_quiz.dart").is_file():
    raise RuntimeError("Package extraction did not produce required Flutter files.")
print("EGYMT AI Quiz package prepared successfully.")
