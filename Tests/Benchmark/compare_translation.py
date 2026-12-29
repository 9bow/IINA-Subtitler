"""Time the packaged helper or replay its English cues through Translate.swift."""
import json
import os
from pathlib import Path
from statistics import mean
import subprocess
import sys
import tempfile
import time

from translation import group, read_cues


ADDRESS = (Path("Address.ogv"), "0:2", 287104)
BATCHES = [Path("test") / f"batch-{i}" for i in (1, 2, 3)] + [Path("dev/batch-1")]
ENV = {"LC_ALL": "en_US.UTF-8"}


def process(helper, video, engine):
    media, stream, duration = video
    path = str(media.resolve(strict=True))
    with tempfile.TemporaryDirectory(dir=Path.cwd()) as folder:
        control = Path(folder) / "job"
        status = control.with_suffix(".status")
        control.write_text(json.dumps(dict(
            media=path, audio=path, stream=stream, duration=duration, sequence=0, position=0,
            dataDirectory=folder, outputDirectory=folder, target="ko", ffmpeg="",
            recognizer="apple", recognizerPath="", translator="apple" if engine == "apple" else "external",
            translatorPath="" if engine == "apple" else engine,
        )))
        first = None
        start = heartbeat = time.monotonic()
        with subprocess.Popen([helper, control], env=ENV) as proc:
            try:
                while True:
                    now = time.monotonic()
                    if now - heartbeat > 3:
                        control.touch()
                        heartbeat = now
                    code = proc.poll()
                    if status.exists():
                        state = json.loads(status.read_text())
                        if state["state"] == "error":
                            raise RuntimeError(state["message"])
                        if first is None and state["count"] and state.get("path"):
                            first = now - start
                        if state["state"] == "complete":
                            break
                    if code is not None or now - start > 1800:
                        raise RuntimeError(f"Helper stopped or timed out on {media}")
                    time.sleep(0.01)
                if proc.wait(timeout=5) or state["completed"] != duration or not first:
                    raise RuntimeError(f"Incomplete subtitle file for {media}")
            finally:
                if proc.poll() is None:
                    proc.kill()
        cues = list(read_cues(Path(state["path"]), duration))
        if len(cues) != state["count"]:
            raise RuntimeError("Inconsistent subtitle count")
        print(media, len(cues), "cues, first/total seconds", round(first, 3), round(now - start, 3))
        return cues


def prompts():
    return [item for split in ("test", "dev")
            for item in json.loads((Path(split) / "en_us/clips.json").read_text())]


def predictions(rows, clean):
    if clean:
        return [r["text"] for r in rows]
    tracks = json.loads(Path("english.json").read_text())
    if len(tracks) != len(BATCHES) + 1 or sum(map(len, tracks)) != len(rows):
        sys.exit("Results do not match the frozen captions.")
    for cue, row in zip((cue for track in tracks for cue in track), rows):
        cue["text"] = row["text"]
    return [text for track in tracks[1:] for text in group(track, 60)]


def replay(runner, engine, output, clean):
    import numpy as np
    from sacrebleu.metrics import CHRF

    if clean:
        lines = [item["reference"] for item in prompts()]
    else:
        tracks = json.loads(Path("english.json").read_text())
        lines = [cue["text"] for track in tracks for cue in track]
    if Path(output).exists():
        sys.exit("Use a new output filename.")
    result = subprocess.run([runner, engine], input="\n".join(lines) + "\n", text=True,
                            capture_output=True, check=True, env=ENV, timeout=3600)
    rows = [json.loads(line) for line in result.stdout.splitlines()]
    if len(rows) != len(lines):
        sys.exit("Incomplete replay")
    with Path(output).open("x") as file:
        file.write(result.stdout)
    times = np.array([row["elapsed"] for row in rows]) * 1000
    errors = [i for i, row in enumerate(rows, 1) if row.get("error")]
    print(len(rows), "cues, failed indices", errors)
    print("First call (ms)", round(times[0], 1), "warm median/p95 (ms)", np.percentile(times[1:], [50, 95]))
    references = [ref for folder in BATCHES for ref in json.loads((folder / "references.json").read_text())]
    outputs = predictions(rows, clean)
    if len(references) != 240 or len(outputs) != len(references):
        sys.exit("Expected three test batches and one development batch.")
    metric = CHRF(word_order=2)
    print("New 120", metric.corpus_score(outputs[120:], [references[120:]]))
    print("All 240", metric.corpus_score(outputs, [references]), metric.get_signature())


def comet(checkpoint, output, clean):
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TORCH_FORCE_WEIGHTS_ONLY_LOAD"] = "1"
    from comet import load_from_checkpoint

    outputs = predictions([json.loads(line) for line in Path(output).read_text().splitlines()], clean)
    examples = prompts()
    if len(examples) != 240 or len(examples) != len(outputs):
        sys.exit("Expected 240 paired examples.")
    samples = [dict(src=item["reference"], ref=item["translation"], mt=text)
               for item, text in zip(examples, outputs)]
    model = load_from_checkpoint(checkpoint, local_files_only=True)
    # COMET 2.2.7 supplies a multiprocessing context on Macs with MPS.
    scores = model.predict(samples, batch_size=12, gpus=0, accelerator="cpu", num_workers=1,
                           length_batching=False, progress_bar=False).scores
    print("COMET, all 240", mean(scores), "new 120", mean(scores[120:]))


if __name__ == "__main__":
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "freeze":
        if Path("english.json").exists():
            sys.exit("Use a new directory to capture another transcription.")
        videos = [ADDRESS] + [(folder / "Reading.mkv", "0:1", 720000) for folder in BATCHES]
        tracks = [process(args[1], video, "/bin/cat") for video in videos]
        with Path("english.json").open("x") as file:
            json.dump(tracks, file, ensure_ascii=False)
    elif len(args) == 3 and args[0] == "time":
        process(args[1], ADDRESS, args[2])
    elif len(args) == 4 and args[0] in ("replay", "clean"):
        replay(*args[1:], clean=args[0] == "clean")
    elif len(args) == 4 and args[0] == "comet" and args[1] in ("replay", "clean"):
        comet(*args[2:], clean=args[1] == "clean")
    else:
        sys.exit("Usage: compare_translation.py freeze HELPER | time HELPER ENGINE | "
                 "(replay|clean) RUNNER ENGINE OUTPUT | comet (replay|clean) CHECKPOINT OUTPUT")
