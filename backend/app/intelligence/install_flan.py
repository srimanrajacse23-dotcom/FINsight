"""Image build only. Pin both the upstream revision and every downloaded byte."""

import hashlib
import sys
import time
from pathlib import Path
from urllib.request import urlopen

BASE = "https://huggingface.co/onnx-community/flan-t5-small-ONNX/resolve/76988c16f73cadb2c2e13e2d7d85608944223105/"
FILES = {
    "tokenizer.json": "4d4b21a8cc7c0407dafd8ac6215269cd05c8e49a521c3580479b567879526160",
    "onnx/encoder_model_quantized.onnx": "691c4b521a2aad8ff0d1a94e578f507bbfb7b3d939b5b4d233c4a8043a2388dc",
    "onnx/decoder_model_quantized.onnx": "54e7e2e606115068b979fe83cd64f23ee48b7cfde750f3ca9c48ea493bee5c86",
}


def install(root):
    root.mkdir(parents=True, exist_ok=True)
    for file, digest in FILES.items():
        path = root / Path(file).name
        for attempt in range(3):
            try:
                with urlopen(BASE + file, timeout=90) as src, path.open("wb") as dst:
                    while chunk := src.read(262144):
                        dst.write(chunk)
                with path.open("rb") as handle:
                    if hashlib.file_digest(handle, "sha256").hexdigest() != digest:
                        raise ValueError("Model integrity check failed")
                break
            except OSError:
                if attempt == 2:
                    raise
                time.sleep(2**attempt)


if __name__ == "__main__":
    install(Path(sys.argv[1]))
