"""Fetch the official ONNX Runtime for the tests, pinned by its checksum, and print the library's path.

    python scripts/fetch_onnxruntime.py linux-x64|macos-arm64|windows-x64 FOLDER

An app brings its own. Nothing in this package needs this script.
"""
import hashlib
import io
from pathlib import Path
import sys
import tarfile
import urllib.request
import zipfile

VERSION = "1.24.2"
BUILDS = {
    "linux-x64": ("onnxruntime-linux-x64", ".tgz", "43725474ba5663642e17684717946693850e2005efbd724ac72da278fead25e6", "libonnxruntime.so.1.24.2"),
    "macos-arm64": ("onnxruntime-osx-arm64", ".tgz", "0af4fa503e8ea285245b47ee42d0a7461b8156a81270857da0c1d4ecf858abde", "libonnxruntime.1.24.2.dylib"),
    "windows-x64": ("onnxruntime-win-x64", ".zip", "8e3e9c826375352e29cb2614fe44f3d7a4b0ff7b8028ad7a456af9d949a7e8b0", "onnxruntime.dll"),
}


def fetch(target, folder):
    name, ending, checksum, library = BUILDS[target]
    root = f"{name}-{VERSION}"
    with urllib.request.urlopen(f"https://github.com/microsoft/onnxruntime/releases/download/v{VERSION}/{root}{ending}", timeout=120) as answer:
        data = answer.read()
    if hashlib.sha256(data).hexdigest() != checksum:
        raise SystemExit(f"{root}{ending} does not have the pinned checksum.")
    # Only the library, by name: nothing else in the archive is written.
    if ending == ".zip":
        with zipfile.ZipFile(io.BytesIO(data)) as held:
            content = held.read(f"{root}/lib/{library}")
    else:
        with tarfile.open(fileobj=io.BytesIO(data)) as held:
            content = held.extractfile(f"{root}/lib/{library}").read()
    folder.mkdir(parents=True, exist_ok=True)
    (folder / library).write_bytes(content)
    (folder / library).chmod(0o755)
    return folder / library


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in BUILDS:
        raise SystemExit(__doc__)
    print(fetch(sys.argv[1], Path(sys.argv[2]).resolve()))
