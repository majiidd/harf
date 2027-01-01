# Pinned upstream versions. Change them together, then run scripts/update-catalog.py.
TINYASR_REPO=https://github.com/dkaraush/tinyasr.git
TINYASR_COMMIT=82df8aaa266baacd80f54f80459028dd24e55b31
MODELS_REVISION=688bb321efd4609a4ff1378647faba0a6ce4e48e
# Models shipped inside the app; every other language is downloaded on demand.
BUNDLED_MODELS="fa.tzf en-ru-uk.tzf tinylid.bin tinypar.tpar silero_vad.onnx"
