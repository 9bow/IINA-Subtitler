"""Score translations or pre-translation transcripts from fleurs.py --translation."""
import json
from pathlib import Path
import re
import sys


def timestamp(text):
    h, m, s, ms = map(int, re.split("[:,]", text))
    return (h * 3600 + m * 60 + s) * 1000 + ms


def read_cues(path, duration):
    previous_end = 0
    entries = path.read_text().strip().split("\n\n")
    for i, entry in enumerate(entries, 1):
        index, times, *lines = entry.splitlines()
        start, end = map(timestamp, times.split(" --> "))
        if int(index) != i or not previous_end <= start < end <= duration or not lines:
            sys.exit(f"Invalid timing or sequence at cue {i} in {path}.")
        previous_end = end
        yield dict(start=start, end=end, text=" ".join(lines))


def group(cues, count):
    prompts = [[] for _ in range(count)]
    for cue in cues:
        prompts[(cue["start"] + cue["end"]) // 24000].append(cue["text"])
    return [" ".join(parts) for parts in prompts]


def predictions(directory, count):
    subtitles = list(directory.glob("Reading.Subtitler-*.ko.srt"))
    if len(subtitles) != 1:
        sys.exit(f"Expected exactly one complete SRT with target ko in {directory}.")
    cues = list(read_cues(subtitles[0], count * 12000))
    texts = group(cues, count)
    print(directory, len(cues), "cues,", sum(bool(t) for t in texts), "of", len(texts), "prompts")
    return texts


if __name__ == "__main__":
    batches = sorted(Path(".").glob("batch-*/references.json"), key=lambda f: int(f.parent.name.split("-")[1]))
    if not batches:
        sys.exit("Run fleurs.py --translation first.")
    if sys.argv[1:] == ["--speech"]:
        from score import error, normalize

        clips = json.loads(Path("en_us/clips.json").read_text())
        texts = [t for path in batches for t in predictions(path.parent, 60)]
        if len(clips) != len(texts):
            sys.exit(f"Expected {len(clips)} English prompts.")
        pairs = [(normalize(c["reference"]), normalize(t)) for c, t in zip(clips, texts)]
        print("WER", error(pairs, str.split), "CER", error(pairs, lambda t: "".join(t.split())))
    elif len(sys.argv) == 1:
        from sacrebleu.metrics import CHRF

        for path in batches:
            references = json.loads(path.read_text())
            metric = CHRF(word_order=2)
            print(metric.corpus_score(predictions(path.parent, len(references)), [references]), metric.get_signature())
    else:
        sys.exit("Usage: translation.py [--speech]")
