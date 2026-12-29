"""Stream a reproducible subset of FLEURS test recordings into the working directory."""
import argparse
import json
import pathlib
import subprocess
import tarfile
import urllib.request

ROOT = "https://huggingface.co/datasets/google/fleurs/resolve/70bb2e84b976b7e960aa89f1c648e09c59f894dd/data"
parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--translation", nargs="?", const=2, type=int, metavar="BATCHES",
                  help="Generate batches of 60 English recordings with Korean references (default 2).")
mode.add_argument("--languages", action="store_true", help="Select two short recordings per language for languages.py.")
parser.add_argument("--split", choices=["test", "dev"], default="test")
args = parser.parse_args()
batches = args.translation
parallel = batches is not None
if parallel and batches < 1:
    parser.error("Choose at least one batch.")
languages = [("en_us", "en"), ("ko_kr", "ko"), ("ja_jp", "ja"), ("cmn_hans_cn", "zh")]
count = 60 * batches if parallel else 60
limit = 10 if parallel else 12
if args.languages:
    count, limit = 2, 6.8
if parallel:
    with urllib.request.urlopen(f"{ROOT}/ko_kr/{args.split}.tsv", timeout=60) as response:
        korean = {r[0]: r[2] for r in (line.decode().strip().split("\t") for line in response)}
    languages = languages[:1]
for name, language in languages:
    directory = pathlib.Path(name)
    directory.mkdir(exist_ok=True)
    base = f"{ROOT}/{name}"
    with urllib.request.urlopen(f"{base}/{args.split}.tsv", timeout=60) as response:
        rows = [line.decode().strip().split("\t") for line in response]
    references = {row[1]: row for row in rows}
    seen = set()
    clips = []
    with urllib.request.urlopen(f"{base}/audio/{args.split}.tar.gz", timeout=120) as response, \
         tarfile.open(fileobj=response, mode="r|gz") as archive:
        for entry in archive:
            filename = pathlib.Path(entry.name).name
            row = references.get(filename)
            if not row or row[0] in seen or not entry.isfile() or entry.size > 4_000_000:
                continue
            if parallel and row[0] not in korean:
                continue
            pcm = subprocess.check_output(
                ["ffmpeg", "-v", "error", "-f", "wav", "-i", "pipe:0", "-ar", "16000",
                 "-ac", "1", "-f", "f32le", "pipe:1"], input=archive.extractfile(entry).read())
            seconds = len(pcm) / 64000
            if not 3 <= seconds <= limit:
                continue
            seen.add(row[0])
            path = directory / f"{len(clips):03}.raw"
            path.write_bytes(pcm)
            clips.append(dict(path=str(path), language=language, seconds=seconds, file=filename, reference=row[2]))
            if parallel:
                clips[-1]["translation"] = korean[row[0]]
            if len(clips) == count:
                break
    if len(clips) != count:
        parser.error(f"{name} {args.split} has only {len(clips)} eligible clips, requested {count}.")
    (directory / "clips.json").write_text(json.dumps(clips, ensure_ascii=False))
    (directory / "first.json").write_text(json.dumps(clips[:1], ensure_ascii=False))
    print(name, len(clips), sum(c["seconds"] for c in clips), flush=True)

if parallel:
    for batch in range(batches):
        directory = pathlib.Path(f"batch-{batch + 1}")
        directory.mkdir(exist_ok=True)
        sample = clips[batch * 60:(batch + 1) * 60]
        (directory / "references.json").write_text(json.dumps([c["translation"] for c in sample]))
        # Put one utterance in each 12-second interval. The reference text stays outside the MKV.
        audio = b"".join(bytes(64000) + pathlib.Path(c["path"]).read_bytes().ljust(11 * 64000, b"\x00")
                         for c in sample)
        subprocess.run(["ffmpeg", "-v", "error", "-n", "-f", "lavfi", "-i", "testsrc=size=800x450:rate=2:duration=720",
                        "-f", "f32le", "-ar", "16000", "-ac", "1", "-i", "pipe:0", "-map", "0:v", "-map", "1:a",
                        "-c:v", "libx264", "-crf", "28", "-pix_fmt", "yuv420p", "-g", "4",
                        "-c:a", "pcm_s16le", str(directory / "Reading.mkv")], input=audio, check=True)
