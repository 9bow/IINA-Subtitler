# Speech and translation workers

Built-in transcription uses Apple Speech or an optional TinyASR model. Built-in translation uses Apple's installed translation models. Both choices are independent. Local speech detection and language identification run before either worker receives input.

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

## TinyASR

In the plugin settings, choose a model under **TinyASR** and click **Download**. Wait for **Ready**, then select the engines you want. Automatic detection uses TinyLID once its local checksum matches, including after a speech model download. It falls back to Apple Speech if the model or checksum is missing or damaged. Explicit choices stay fixed. The effective detector determines which checkpoint to resume. Choose the previous detector to finish an older job if the automatic choice changes.

- With Apple transcription, a low-confidence TinyLID result for an unavailable language can be checked against installed Apple speech models. The check uses only plausible candidates and skips explicit source languages, target matches and speech installation requests. See [the playback tests](dialogue.md).
- For detection alone, select TinyLID (about 4 MB). Leave the spoken language blank.
- For transcription, select the spoken language (English, Korean, Japanese or Mandarin). The first language also fetches TinyLID and the shared Silero model as needed. Later languages add only their own files. TinyLID is a classifier and cannot transcribe audio by itself.
- The helper downloads from [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR/tree/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models). It checks the compressed SHA-256 before extracting each file, then atomically moves it into the plugin data directory. Requesting a model again verifies the saved files and repairs missing or corrupt ones. Playback is offline. No external dynamic library or Python installation is needed for these models.
- If detection is wrong, enter a language code in **Spoken language**. Changing this override, the automatic detector or the recognition engine separates cached subtitles.

## MLX translation on Apple Silicon

The [translation worker](../examples/mlx_translate_worker.py) translates between English, Korean, Japanese and Chinese, including Simplified and Traditional Chinese output. It uses a local MLX LM checkpoint, runs offline and keeps the model loaded for the job. Apple Speech remains available as the recognizer. The worker accepts regional variants of the four languages. For example, macOS sends `zh` for Simplified Chinese and `zh-TW` for Traditional Chinese. Unsupported languages return an error. The [four-language checks](validation.md#four-language-checks) used HY-MT 1.5 7B.

These commands prepare a separate environment and a pinned 4-bit HY-MT 1.5 7B model. The weights alone take about 4.2 GB. Review the model's terms before downloading. No MLX weights or Python environment are included in the plugin.

```sh
python3.12 -m venv --copies .build/mt-env
.build/mt-env/bin/python -m pip install mlx-lm==0.32.2 mlx==0.33.0 transformers==5.27.1
.build/mt-env/bin/hf download mlx-community/HY-MT1.5-7B-4bit \
  --revision 806395bf6a0be05660f5b44519152582c7336715 \
  --include '*.json' '*.jinja' '*.safetensors' '*.model' 'merges.txt' \
  --local-dir .build/mt-hy7
```

Save the following as an executable script with your absolute project path. In IINA, choose **External program / MLX** for translation, enter the absolute script path under **Text worker** and choose **Translate to** (for example, **Korean**). Each request contains one source cue and the language codes. The worker receives no audio, previous cues or reference translation.

```sh
#!/bin/sh
root="/absolute/path/to/IINA-Subtitler"
export HF_HOME="$root/.build/mt-cache" PYTHONDONTWRITEBYTECODE=1
exec "$root/.build/mt-env/bin/python" "$root/examples/mlx_translate_worker.py" "$root/.build/mt-hy7"
```

Use a separate launcher path and model folder for each [tested snapshot](translation.md). Each call has a 256-token limit. An empty or unfinished reply is retried once with a repetition penalty. If the retry fails, the plugin saves completed cues and leaves the current interval open. The smaller Qwen3 models sometimes returned English for a Korean request. Check the comparison before choosing a model.

Reopen the file or choose **Generate or resume subtitles** after switching. A different worker path starts a separate subtitle job. Select **Apple Translation** to return to the built-in engine and its earlier progress.
