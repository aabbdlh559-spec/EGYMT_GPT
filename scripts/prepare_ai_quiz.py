#!/usr/bin/env python3
"""Unpack the vendored, pinned EGYMT AI Quiz Flutter package."""
import base64
from io import BytesIO
from pathlib import Path, PurePosixPath
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "packages" / "EGYMT_AI_Quiz_v3.zip.base64"
DEST = ROOT / "packages" / "egymt_ai_quiz"

if (DEST / "pubspec.yaml").is_file() and (DEST / "lib" / "egymt_ai_quiz.dart").is_file():
    print("EGYMT AI Quiz package already prepared.")
    raise SystemExit(0)

if not SOURCE.is_file():
    raise FileNotFoundError(f"Vendored source archive missing: {SOURCE}")

encoded_archive = "".join(SOURCE.read_text(encoding="ascii").split())
archive_bytes = base64.b64decode(encoded_archive, validate=True)

with ZipFile(BytesIO(archive_bytes)) as archive:
    names = set(archive.namelist())
    package_prefix = None

    # Locate the package by its required Flutter manifest and public entry point.
    for name in names:
        if not name.endswith("/pubspec.yaml") and name != "pubspec.yaml":
            continue
        parent = str(PurePosixPath(name).parent)
        candidate = "" if parent == "." else parent.rstrip("/") + "/"
        if candidate + "lib/egymt_ai_quiz.dart" in names:
            package_prefix = candidate
            break

    if package_prefix is None:
        manifests = [name for name in names if name.endswith("/pubspec.yaml") or name == "pubspec.yaml"]
        raise RuntimeError(
            "Could not locate AI Quiz Flutter package: expected pubspec.yaml and "
            "lib/egymt_ai_quiz.dart in the same directory. "
            f"Archive manifests found: {manifests[:10]}"
        )

    DEST.mkdir(parents=True, exist_ok=True)
    for item in archive.infolist():
        if not item.filename.startswith(package_prefix) or item.is_dir():
            continue
        relative = item.filename[len(package_prefix):]
        if not relative:
            continue
        target = (DEST / relative).resolve()
        if DEST.resolve() not in target.parents:
            raise RuntimeError(f"Unsafe path in source archive: {item.filename}")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(archive.read(item))

if not (DEST / "pubspec.yaml").is_file() or not (DEST / "lib" / "egymt_ai_quiz.dart").is_file():
    raise RuntimeError("Package extraction did not produce required Flutter files.")
print(f"EGYMT AI Quiz package prepared successfully from {package_prefix}")
