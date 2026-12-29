"""Start with an absolute Python interpreter and the path to a local MLX Whisper model."""
import base64
import json
from pathlib import Path
import sys

import mlx_whisper
import numpy as np

model = Path(sys.argv[1]).resolve(strict=True)
for line in sys.stdin:
    request = json.loads(line)
    audio = np.frombuffer(base64.b64decode(request["pcm_f32le_16000"]), dtype="<f4")
    result = mlx_whisper.transcribe(
        audio, path_or_hf_repo=str(model), language=request["source"],
        condition_on_previous_text=False, temperature=0.0, without_timestamps=True,
    )
    print(json.dumps({"text": result["text"]}), flush=True)
