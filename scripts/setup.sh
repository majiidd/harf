#!/bin/bash
# Fetches and builds tinyasr, and downloads the models that ship inside the app. Safe to run again.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/versions.sh

command -v cargo >/dev/null || { echo "Rust is needed: https://rustup.rs" >&2; exit 1; }

if [ "$(git -C vendor/tinyasr rev-parse HEAD 2>/dev/null)" != "$TINYASR_COMMIT" ]; then
    echo "Fetching tinyasr ${TINYASR_COMMIT:0:7}"
    rm -rf vendor/tinyasr
    git init -q vendor/tinyasr
    git -C vendor/tinyasr remote add origin "$TINYASR_REPO"
    # Only the source: the repository also carries every model.
    git -C vendor/tinyasr sparse-checkout set src include
    git -C vendor/tinyasr fetch -q --depth 1 --filter=blob:none origin "$TINYASR_COMMIT"
    git -C vendor/tinyasr checkout -q FETCH_HEAD
fi
(cd vendor/tinyasr && MACOSX_DEPLOYMENT_TARGET=14.0 cargo build -q --release --features c-api)

mkdir -p models
field() { /usr/bin/plutil -extract "$1" raw -o - Resources/catalog.json; }
fetch() {
    local index=$1 file url sha
    file=$(field "$index.file"); url=$(field "$index.url"); sha=$(field "$index.sha256")
    # The marker holds the checksum of the download that the unpacked file came from.
    [ -f "models/$file" ] && [ "$(cat "models/$file.sha256" 2>/dev/null)" = "$sha" ] && return
    echo "Downloading $file"
    curl -fsSL --retry 3 "$url" -o "models/$file.gz"
    echo "$sha  models/$file.gz" | shasum -a 256 -c - >/dev/null
    gunzip -f "models/$file.gz"
    echo "$sha" > "models/$file.sha256"
}
jobs=()
for ((i = 0; ; i++)); do
    file=$(field "$i.file" 2>/dev/null) || break
    case " $BUNDLED_MODELS " in *" $file "*) fetch "$i" & jobs+=($!) ;; esac
done
for job in "${jobs[@]}"; do wait "$job"; done
echo "Ready. Next: make app"
