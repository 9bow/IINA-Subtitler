"""Score measure output in the directory populated by fleurs.py."""
import json
from pathlib import Path
from statistics import median
import unicodedata


def normalize(text):
    text = unicodedata.normalize("NFKC", text).casefold()
    return "".join(c for c in text if c.isspace() or unicodedata.category(c)[0] in "LMN")


def distance(a, b):
    row = list(range(len(b) + 1))
    for i, x in enumerate(a):
        prev, row = row, [i + 1]
        for j, y in enumerate(b):
            row.append(min(prev[j + 1] + 1, row[j] + 1, prev[j] + (x != y)))
    return row[-1]


def error(pairs, tokenize):
    edits = total = 0
    for reference, text in pairs:
        a, b = tokenize(reference), tokenize(text)
        edits += distance(a, b)
        total += len(a)
    return f"{edits / total * 100:.2f}"


if __name__ == "__main__":
    print("language engine WER CER first_ms restart_median_ms warm_median_ms warm_RTF")
    for file in sorted(Path(".").glob("*/clips.json")):
        clips = json.loads(file.read_text())
        detection = file.with_name("detect.jsonl")
        if detection.exists():
            detected = [json.loads(line) for line in detection.read_text().splitlines()]
            assert [r["path"] for r in detected] == [c["path"] for c in clips]
            print(file.parent.name, "detected", sum(r["text"] == c["language"] for r, c in zip(detected, clips)), "/", len(clips))
        for engine in ("apple", "whisper", "mlx", "turbo"):
            results = file.with_name(engine + ".jsonl")
            if not results.exists():
                continue
            rows = [json.loads(line) for line in results.read_text().splitlines()]
            if len(rows) != len(clips):
                continue
            assert [r["path"] for r in rows] == [c["path"] for c in clips]
            pairs = [(normalize(c["reference"]), normalize(r["text"])) for c, r in zip(clips, rows)]
            wer = error(pairs, str.split) if clips[0]["language"] in ("en", "ko") else "-"
            cer = error(pairs, lambda text: "".join(text.split()))
            times = [r["elapsed"] for r in rows]
            rtf = sum(times[1:]) / sum(c["seconds"] for c in clips[1:])
            starts = file.with_name(engine + "-start.jsonl")
            fresh = [json.loads(row)["elapsed"] for row in starts.read_text().splitlines()] if starts.exists() else []
            print(file.parent.name, engine, wer, cer, round(times[0] * 1000),
                  round(median(fresh) * 1000) if fresh else "-", round(median(times[1:]) * 1000), f"{rtf:.4f}")
