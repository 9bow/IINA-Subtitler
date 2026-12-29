"""Check all source and target pairs with the samples from fleurs.py --languages."""
import argparse
import json
from pathlib import Path
import re
from statistics import median
import subprocess
import tempfile
import time

from translation import read_cues


def video(directory, path):
    clips = json.loads((directory / "clips.json").read_text())
    if len(clips) != 2 or max(c["seconds"] for c in clips) > 7:
        raise ValueError("Run fleurs.py --languages in an empty working directory first.")
    pcm = b"".join(bytes(64000) + Path(c["path"]).read_bytes().ljust(7 * 64000, b"\0") for c in clips)
    subprocess.run(["ffmpeg", "-v", "error", "-n", "-f", "lavfi", "-i", "testsrc2=size=800x450:rate=2:duration=16",
                    "-f", "f32le", "-ar", "16000", "-ac", "1", "-i", "pipe:0", "-map", "0:v", "-map", "1:a",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-g", "4", "-c:a", "pcm_s16le", "-t", "16", path],
                   input=pcm, check=True)


def check(movie, source, target, folder):
    folder.mkdir()
    request = dict(media=str(movie), audio=str(movie), stream="0:1", duration=16000, position=0, sequence=0,
                   dataDirectory=str(folder), outputDirectory=str(folder), target=target, ffmpeg="",
                   recognizer="apple", recognizerPath="", translator="external" if args.worker else "apple",
                   translatorPath=str(args.worker.resolve(strict=True)) if args.worker else "")
    control = folder / "job"
    control.write_text(json.dumps(request))
    start = time.monotonic()
    proc = subprocess.run([args.helper, control], env={"LC_ALL": "en_US.UTF-8"}, timeout=29)
    elapsed = time.monotonic() - start
    state = json.loads(control.with_suffix(".status").read_text())
    if proc.returncode:
        raise RuntimeError(state.get("message", state))
    if source == target[:2]:
        if state["state"] != "same" or any(folder.glob("*.srt")):
            raise RuntimeError(f"Expected a language match for {source} and {target}")
        print(source, target, "skipped")
        return
    if state["state"] != "complete" or state["completed"] != 16000 or state["count"] != 2:
        raise RuntimeError(state)
    cues = list(read_cues(Path(state["path"]), 16000))
    pattern = {"en": "[A-Za-z]", "ko": "[가-힣]", "ja": "[ぁ-んァ-ン]", "zh": "[一-鿿]"}[target[:2]]
    if len(cues) != 2 or any(not re.search(pattern, c["text"]) for c in cues):
        raise RuntimeError(f"Unexpected {source} to {target} captions: {cues}")
    print(source, target, round(elapsed, 3), [c["text"] for c in cues], flush=True)
    return elapsed


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("helper", type=Path)
parser.add_argument("--worker", type=Path, help="Optional executable translation worker. Defaults to Apple Translation.")
args = parser.parse_args()
times = []
with tempfile.TemporaryDirectory(dir=Path.cwd()) as tmp:
    for name, source in [("en_us", "en"), ("ko_kr", "ko"), ("ja_jp", "ja"), ("cmn_hans_cn", "zh")]:
        movie = Path(tmp) / (source + ".mkv")
        video(Path(name), movie)
        for target in ["en", "ko", "ja", "zh-Hans", "zh-Hant"]:
            elapsed = check(movie, source, target, Path(tmp) / f"{source}-{target}")
            if elapsed is not None:
                times.append(elapsed)
print(len(times), "translations, median seconds", round(median(times), 3))
