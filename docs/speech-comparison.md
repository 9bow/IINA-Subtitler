# Video speech comparison, 1.2.1

On an Apple M5 running macOS 26.5.1, Apple and TinyLID both identified 114 of 120 clips. TinyLID took 110 ms at the median versus 396 ms for Apple. Automatic detection therefore uses an installed, verified TinyLID and falls back to Apple when unavailable. It never downloads a model. Explicit selections remain available.

Apple Speech remains the transcription default. It had lower pooled word and character error rates and lower median latency. We treated differences of at most one percentage point in detection accuracy or in both transcription rates as ties for speed selection. Korean results were mixed. TinyASR had lower word error, while Apple had slightly lower character error and took less than half the time. English TinyASR returned empty text on 11 clips per pass (4 talk, 7 music), making its short latency misleading.

## Results

Detection cells give correct clips / total. Transcription cells give WER / CER in percent, lower is better. Parentheses show median milliseconds per clip across both passes. Each language has 10 solo clips, 10 clips from a conversation and the same 10 conversation clips with added music.

| Language | Condition | Apple detection | TinyLID | Apple Speech | TinyASR |
|---|---|---|---|---|---|
| ko | all | 30/30 (363.25) | 30/30 (98.76) | 36.79/23.05 (77.12) | 34.78/23.42 (194.94) |
| ko | solo | 10/10 (398.22) | 10/10 (152.70) | 18.67/3.08 (82.44) | 13.33/3.96 (230.10) |
| ko | talk | 10/10 (343.03) | 10/10 (96.80) | 39.29/26.21 (76.07) | 37.50/26.90 (200.00) |
| ko | music | 10/10 (336.49) | 10/10 (94.37) | 46.43/35.52 (74.79) | 46.43/35.17 (192.91) |
| ja | all | 30/30 (385.66) | 30/30 (109.63) | 17.13/15.27 (107.36) | 34.26/33.85 (261.30) |
| ja | solo | 10/10 (389.24) | 10/10 (108.43) | 24.12/19.85 (101.94) | 26.32/25.91 (274.40) |
| ja | talk | 10/10 (386.16) | 10/10 (115.23) | 12.14/12.38 (111.00) | 33.93/33.53 (244.68) |
| ja | music | 10/10 (380.73) | 10/10 (112.78) | 16.43/14.37 (113.67) | 41.07/40.72 (245.35) |
| zh | all | 30/30 (392.13) | 30/30 (111.80) | 15.40/11.23 (111.60) | 18.23/14.55 (169.06) |
| zh | solo | 10/10 (380.91) | 10/10 (121.31) | 12.80/7.20 (104.60) | 10.40/6.36 (198.33) |
| zh | talk | 10/10 (391.61) | 10/10 (112.15) | 15.45/12.12 (113.80) | 20.45/17.36 (166.76) |
| zh | music | 10/10 (394.92) | 10/10 (106.71) | 16.82/12.95 (111.60) | 20.45/17.08 (162.90) |
| en | all | 24/30 (481.64) | 24/30 (112.39) | 48.70/39.01 (142.79) | 67.22/62.41 (102.96) |
| en | solo | 9/10 (495.61) | 10/10 (109.60) | 7.86/7.38 (129.27) | 15.00/11.66 (136.74) |
| en | talk | 7/10 (482.83) | 7/10 (115.20) | 59.00/46.87 (151.01) | 77.50/71.80 (92.49) |
| en | music | 8/10 (461.92) | 7/10 (112.04) | 67.00/55.22 (148.03) | 93.50/91.64 (87.20) |
| all | all | 114/120 (396.22) | 114/120 (110.32) | 27.14/25.19 (107.42) | 38.32/40.16 (178.89) |
| all | solo | 39/40 (410.04) | 40/40 (112.56) | 16.90/10.21 (101.84) | 18.31/13.64 (194.27) |
| all | talk | 37/40 (390.55) | 37/40 (112.03) | 28.33/28.18 (113.46) | 41.50/44.74 (170.71) |
| all | music | 38/40 (394.92) | 37/40 (106.76) | 33.13/33.59 (110.11) | 49.14/55.73 (173.78) |

All detection misses were English. The two detectors missed different clips. With added music Apple identified one more clip and on solo speech TinyLID identified one more. Set the spoken language manually for difficult recordings.

### Japanese speech boundaries

The original Japanese TinyASR path scored 55.96/54.35. Draining results before and after finalizing gave the same scores. Adding 400 ms of silence just before the samples scored 35.15/34.70, just after scored 55.33/53.71 and both scored 34.26/33.85. The change helps recover speech at tight clip boundaries. The precise internal cause is uncertain. Padding both ends raised English empty results from 11 to 13 and increased Korean WER. Only the Japanese recognizer receives padding. Media time, detection and cue boundaries are unchanged. This was tuned and remeasured on the same clips, so these are exploratory results.

## Protocol

- Eight Wikimedia Commons videos supplied 80 original intervals. Adding 40 paired music mixes gives 844.2 seconds including repeats. Conversation denotes the source scene. A short interval may contain only one speaker. This small sample cannot establish general accuracy across speakers or genres.
- Use the matching caption revision and the one-based cue ranges below. Extract mono 16 kHz Float32 PCM from the first cue start through the last cue end. Join caption text without spaces for Japanese and Mandarin, with spaces otherwise. Remove English speaker labels and parentheticals. For the ASMR clip omit overlay cues 13, 17, 27, 29, 32, 34, 36, 42 and 44 from the reference and strip bracketed captions and editorial lead-ins. Published captions can omit fillers, spell numbers differently or paraphrase. Errors include these differences.
- For each language mix [the public-domain 1904 recording](https://commons.wikimedia.org/?curid=21992948) from 60 seconds onward consecutively into the talk clips at 8 dB below each original track by standard deviation. Peak-normalize each condition to 0.94. This isolates added music on real dialogue. It does not represent every production soundtrack.
- Run detection and transcription separately. Detection includes SoundAnalysis and classification on detected speech. Transcription gets the known language and full interval, separating recognition errors from detection errors. Each language and mode starts a new process. The first recognition includes model initialization, later calls reuse it. Times exclude media decoding, PCM reads, automatic detector selection, translation and player rendering.
- Run twice, reversing mode order for the second pass. Rerun Japanese TinyASR twice after the padding change. Text and detected language repeated exactly. Count each clip once for accuracy and pool both passes for latency. Empty recognition counts as deletions. No engine exceptions occurred.
- Apply Unicode NFKC, case folding and punctuation removal. Compare characters without spaces. Count words by whitespace for English and Korean, fugashi 1.5.2 with unidic-lite 1.0.8 for Japanese, and jieba 0.42.1 without HMM after OpenCC t2s (opencc-python-reimplemented 0.1.7) for Mandarin. Divide summed edit distances by total reference units. Languages contribute different denominators.

| File | Source | Captions | Cue ranges |
|---|---|---|---|
| ko1 | [Lee livestream](https://commons.wikimedia.org/?curid=165072914) | [1111756221](https://commons.wikimedia.org/w/index.php?oldid=1111756221) | 1-2, 3-4, 5, 6, 7, 8-9, 10, 11, 12, 13 |
| ko4 | [Marie ASMR interview](https://commons.wikimedia.org/?curid=203782407) | [1306466298](https://commons.wikimedia.org/w/index.php?oldid=1306466298) | 1-5, 7-8, 10-14, 15-19, 25-28, 29-31, 32-33, 34-36, 37-39, 40-45 |
| ja1 | [Digital Agency remarks](https://commons.wikimedia.org/?curid=153435937) | [1143975878](https://commons.wikimedia.org/w/index.php?oldid=1143975878) | 9-10, 11, 12, 13-14, 15-16, 17-18, 19, 20-21, 22, 23-24 |
| ja2 | [Aso school interview](https://commons.wikimedia.org/?curid=122294413) | [1144084964](https://commons.wikimedia.org/w/index.php?oldid=1144084964) | 4-5, 6-8, 9-10, 11-12, 13-14, 15-17, 18-20, 21-22, 23-24, 25-28 |
| zh1 | [BNO briefing](https://commons.wikimedia.org/?curid=101213728) | [686143185](https://commons.wikimedia.org/w/index.php?oldid=686143185) | 1-2, 3-4, 5-6, 7-8, 9, 10, 11-12, 13-14, 15-16, 17 |
| zh2 | [Geekerwan roundtable](https://commons.wikimedia.org/?curid=157537065) | [979826861](https://commons.wikimedia.org/w/index.php?oldid=979826861) | 6-7, 8-11, 12-14, 15-16, 17-18, 19-20, 21-23, 24-25, 26-28, 29-30 |
| en2 | [Attenborough opening](https://commons.wikimedia.org/?curid=54292080) | [1143798326](https://commons.wikimedia.org/w/index.php?oldid=1143798326) | 1-2, 3-4, 5, 6, 7, 8, 9-10, 11-12, 13, 14-16 |
| en3 | [Iowa diner visit](https://commons.wikimedia.org/?curid=53786256) | [225179214](https://commons.wikimedia.org/w/index.php?oldid=225179214) | 2-4, 5-7, 9-12, 14-15, 16-19, 21-23, 24-28, 30-32, 33-37, 38-41 |

Build the measurement binary as in [validation](validation.md). In a scratch directory create one JSON array per language named ko.clips, ja.clips, zh.clips and en.clips. Each entry needs a PCM file path in `path`, a two-letter `language`, caption `reference` and `typ` of solo, talk or music. Set MODELS to the absolute data directory containing the installed TinyASR folder. Install the scoring packages above in a local Python environment.

```bash
for trial in 0 1; do
  modes=(detect tiny-detect apple tiny)
  if [ "$trial" = 1 ]; then modes=(tiny apple tiny-detect detect); fi
  for lang in ko ja zh en; do
    for mode in "${modes[@]}"; do
      "$cache/measure" "$lang.clips" "$mode" "$MODELS" > "$lang.$mode.$trial"
    done
  done
done
python3 "$root/Tests/Benchmark/videos.py"
```

## Player verification

Installed the universal 1.2.1 package in IINA 1.5.2. Tested the first clip per language and condition as video with PCM audio. Automatic detection selected TinyLID in all 12 cases, verified via the generated filename and effective engine key. Apple Speech and Apple Translation produced Korean subtitles for English, Japanese and Mandarin, and English subtitles for Korean. Also repeated the three Japanese clips with the installed TinyASR speech model. In 15 runs, the player selected the generated SRT and the active subtitle text matched its file at all 26 cue midpoints. This verifies playback and timing, not translation fidelity. The package passed 14 integration tests including automatic fallback without models, seek and restart.
