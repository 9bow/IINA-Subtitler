"""Score two runs of Measure.swift on captioned video clips. See docs/speech-comparison.md."""
import json
from pathlib import Path
from statistics import median

import fugashi
import jieba
import opencc

from score import distance, normalize

tagger = fugashi.Tagger()
simplify = opencc.OpenCC("t2s")
languages = ("ko", "ja", "zh", "en")
modes = ("detect", "tiny-detect", "apple", "tiny")


def tokens(text, lang):
    text = normalize(text)
    chars = "".join(text.split())
    if lang == "zh":
        chars = simplify.convert(chars)
        return jieba.lcut(chars, HMM=False), chars
    if lang == "ja":
        return [token.surface for token in tagger(chars)], chars
    return text.split(), chars


def measurements(lang, mode):
    clips = json.loads(Path(f"{lang}.clips").read_text())
    runs = []
    for trial in range(2):
        rows = [json.loads(line) for line in Path(f"{lang}.{mode}.{trial}").read_text().splitlines()]
        if [r["path"] for r in rows] != [c["path"] for c in clips]:
            raise ValueError(f"Incomplete or reordered run: {lang}.{mode}.{trial}")
        runs.append(rows)
    for clip, first, second in zip(clips, *runs):
        if first["text"] != second["text"]:
            raise ValueError(f"Score runs separately for unstable output: {clip['path']}")
        if first.get("error") or second.get("error"):
            raise ValueError(f"Engine error: {clip['path']}")
        result = dict(language=lang, group=clip["typ"], times=[first["elapsed"], second["elapsed"]])
        if mode.endswith("detect"):
            result.update(correct=int(first["text"] == lang))
        else:
            words, chars = tokens(clip["reference"], lang)
            w, c = tokens(first["text"], lang)
            result.update(we=distance(words, w), ce=distance(chars, c), words=len(words), chars=len(chars))
        yield result


def summary(rows):
    def total(key):
        return sum(row[key] for row in rows)

    ms = median(t for row in rows for t in row["times"]) * 1000
    if "correct" in rows[0]:
        score = f"{total('correct')}/{len(rows)}"
    else:
        score = f"{100 * total('we') / total('words'):.2f}/{100 * total('ce') / total('chars'):.2f}"
    return f"{score} ({ms:.2f})"


if __name__ == "__main__":
    results = {mode: [r for lang in languages for r in measurements(lang, mode)] for mode in modes}
    for lang in (*languages, "all"):
        for group in ("all", "solo", "talk", "music"):
            cells = [lang, group]
            for rows in results.values():
                cells.append(summary([r for r in rows if lang in ("all", r["language"])
                                      and group in ("all", r["group"])]))
            print("| " + " | ".join(cells) + " |")
