"""Score translations or pre-translation transcripts from fleurs.py --translation."""
import json
from pathlib import Path
import re
import sys


def timestamp(text):
    h, m, s, ms = map(int, re.split("[:,]", text))
    return (h * 3600 + m * 60 + s) * 1000 + ms


def predictions(directory, count):
    subtitles = list(directory.glob("Reading.Subtitler-*.ko.srt"))
    if len(subtitles) != 1:
        sys.exit(f"Expected exactly one complete SRT with target ko in {directory}.")
    prompts = [[] for _ in range(count)]
    previous_end = 0
    entries = subtitles[0].read_text().strip().split("\n\n")
    for i, entry in enumerate(entries, 1):
        index, times, *lines = entry.splitlines()
        start, end = map(timestamp, times.split(" --> "))
        if int(index) != i or not previous_end <= start < end <= count * 12000:
            sys.exit(f"Invalid timing or sequence at cue {i} in {subtitles[0]}.")
        previous_end = end
        prompts[(start + end) // 24000].extend(lines)
    texts = [" ".join(parts) for parts in prompts]
    print(directory, len(entries), "cues,", sum(bool(t) for t in texts), "of", len(texts), "prompts")
    return texts


batches = (Path("batch-1"), Path("batch-2"))
if sys.argv[1:] == ["--speech"]:
    from score import error, normalize

    clips = json.loads(Path("en_us/clips.json").read_text())
    texts = [t for directory in batches for t in predictions(directory, 60)]
    if len(clips) != len(texts):
        sys.exit("Expected 120 English prompts.")
    pairs = [(normalize(c["reference"]), normalize(t)) for c, t in zip(clips, texts)]
    print("WER", error(pairs, str.split), "CER", error(pairs, lambda t: "".join(t.split())))
elif len(sys.argv) == 1:
    from sacrebleu.metrics import CHRF

    for directory in batches:
        references = json.loads((directory / "references.json").read_text())
        metric = CHRF(word_order=2)
        print(metric.corpus_score(predictions(directory, len(references)), [references]), metric.get_signature())
else:
    sys.exit("Usage: translation.py [--speech]")
