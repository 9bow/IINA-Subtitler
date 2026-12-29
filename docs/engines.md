# Speech and translation workers

Built-in transcription uses Apple Speech or the included multilingual Whisper Base Q8_0 model. Built-in translation uses Apple's installed translation models. Both choices are independent. Local speech detection and language identification run before either worker receives input.

## Connect an external engine

Choose **External program / MLX** for the relevant engine in IINA Subtitler preferences. Enter the absolute path to a trusted executable, without arguments. Use a wrapper for arguments, a Python environment, or a local or remote inference client. IINA launches helpers with a minimal environment. Use absolute paths and explicitly supply any required settings. Keep credentials out of plugin preferences and command-line arguments.

The helper starts one process per selected worker for a job. It writes one UTF-8 JSON object per line to standard input, waits for one JSON line on standard output, and reuses the same process. Flush every reply, put diagnostics on standard error, and exit on input EOF. A reply has a 64 KiB limit and a two-minute timeout. A failed request leaves the affected interval unfinished. Use an engine that can safely retry a request.

Each **speech** request contains the detected language code and Base64-encoded mono 16 kHz Float32 little-endian PCM for one speech interval. No container header is included.

```json
{"source":"en","pcm_f32le_16000":"AAAAAA=="}
```

Each **translation** request contains only these fields.

```json
{"source":"en","target":"ko","text":"Good morning."}
```

Return a string in `text`, for example `{"text":"Good morning."}`, or return `{"error":"Model unavailable"}`. An empty speech reply indicates no usable speech. An empty translation is an error. The helper supplies timing and numbering. Do not return SRT, Markdown or progress messages.

## MLX Whisper on Apple Silicon

The [included Python adapter](../examples/mlx_whisper_worker.py) was tested with Python 3.12, mlx-whisper 0.4.3 and MLX 0.33.0. This is optional. From a local checkout, prepare a virtual environment and model directory, for example with the following commands. These downloads are separate from the built-in engines.

```sh
python3.12 -m venv --copies .build/mlx-env
.build/mlx-env/bin/python -m pip install mlx-whisper==0.4.3 mlx==0.33.0
.build/mlx-env/bin/hf download mlx-community/whisper-base-mlx \
  config.json weights.npz --local-dir .build/mlx-base
```

Make a launcher such as `run-mlx` using your absolute checkout directory. Give it execute permission with `chmod +x run-mlx` and enter its full path under **Speech worker**.

```sh
#!/bin/sh
root="/absolute/path/to/IINA-Subtitler"
export HF_HUB_OFFLINE=1
exec "$root/.build/mlx-env/bin/python" "$root/examples/mlx_whisper_worker.py" "$root/.build/mlx-base"
```

For the larger model in the [comparison](validation.md), download `mlx-community/whisper-large-v3-turbo-q4` to a separate directory and use a different launcher path. The launcher path is part of the progress key. Changing the model behind an unchanged path can reuse an earlier translation.

An external translation worker can use the same protocol with its own local model or service. Select it only if you trust its data handling, network use and cost policy. The bundled plugin makes no automatic fallback to a remote provider.
