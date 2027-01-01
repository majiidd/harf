#!/usr/bin/env python3
"""Writes Resources/catalog.json: every model file, its languages, size and checksum, pinned to one revision."""
import json
import pathlib
import re
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
REVISION = re.search(r"^MODELS_REVISION=(\w+)", (ROOT / "scripts/versions.sh").read_text(), re.M).group(1)
LIBRARY_VERSION = 10  # tinyasr_version() of the pinned library
HF = "https://huggingface.co"
REPO = "TelegramMessenger/TinyASR"
HELPERS = {"tinylid", "tinypar", "silero-vad"}


def fetch(url):
    with urllib.request.urlopen(url, timeout=60) as response:
        return json.load(response)


blobs = {
    s["rfilename"]: s
    for s in fetch(f"{HF}/api/models/{REPO}/revision/{REVISION}?blobs=true")["siblings"]
}

# For each language code, the newest entry this library version can read.
best = {}
entries = [e for e in fetch(f"{HF}/{REPO}/resolve/{REVISION}/models.json") if e["version"] <= LIBRARY_VERSION]
for entry in entries:
    for code in entry["languages"]:
        if code not in best or entry["version"] > best[code]["version"]:
            best[code] = entry

models = []
for entry in entries:
    codes = [c for c in entry["languages"] if best[c] is entry]
    if not codes:
        continue
    path = "models/" + entry["model"].rsplit("/", 1)[1]
    blob = blobs[path]
    models.append({
        "file": path.removeprefix("models/").removesuffix(".gz"),
        "helper": set(codes) <= HELPERS,
        "languages": codes,
        "url": f"{HF}/{REPO}/resolve/{REVISION}/{path}",
        "size": blob["size"],
        "sha256": blob["lfs"]["sha256"],
    })

out = ROOT / "Resources/catalog.json"
out.write_text(json.dumps(models, ensure_ascii=False, indent=2) + "\n")
print(f"{out.relative_to(ROOT)}: {len(models)} files")
