# Dialogue and language detection in 1.3.0

## Failure analysis

The [previous comparison](speech-comparison.md) found 24/30 correct English classifications for each detector. They missed different clips.

- TinyLID missed the same three diner conversations with and without the added music. Its top labels were Norwegian, Danish, Cantonese and Latvian, with scores from 0.22 to 0.43 on the detected speech. Removing the music alone did not fix them. On the test Mac those labels had no corresponding Apple recognizer. The first language decision applies to the entire job, so one wrong guess could prevent any subtitles.
- Apple compared mean transcription confidence across installed languages. Four of six misses involved a winning transcript of only one to five characters against 46 to 106 characters for English. The new score discounts very short results, scaling confidence by up to one at 2.5 characters per second. This is a heuristic and can still fail on brief or mixed-language speech.
- When TinyLID and Apple transcription are paired, a top score under 0.50 for an unavailable language can trigger a second check. Only installed languages with TinyLID scores of at least 0.05 are tested. A candidate needs an adjusted Apple confidence of at least 0.40. A strong winner, target match, explicit source, install request or fewer than two installed language codes bypasses this check. No new model is fetched. Scores are model outputs, not calibrated probabilities.
- Music masks quieter speech, and splitting short pauses into separate recognizer calls loses context. The diner recording also contains overlapping voices. The published captions can differ from what is audible. We cannot assign a fraction of the errors to overlap alone.

## Controlled checks

On the 120 original test inputs with known language, Apple recognition of whole clips scored 27.14% WER and 25.19% CER. Applying a 120 Hz high-pass filter scored 26.78% and 24.65%. Added-music clips went from 33.13% / 33.59% to 32.51% / 32.50%. A separate adaptive noise reduction experiment scored 27.60% / 25.36% overall and was discarded. Reducing the voice classifier threshold from 0.50 to 0.25 while widening the pause limit also worsened WER on the previously successful clips.

The release filters only the Apple recognizer input. Apple Speech gets neighbouring turns together across gaps of at most one second, with an eight-second cap. Detection uses the original speech samples. This does not isolate individual voices. Cue count and timing may change.

## Player protocol

Use the same [source files, captions, cue ranges, music mixes and tokenizers](speech-comparison.md) as in 1.2.1. For a separate check use later English interview cues 17-20, 21, 22-23, 24-26, 27-29, 30-33, 34-35 and 36-38, removing speaker labels. Repeat these eight intervals with the same music starting at 125 seconds. These are unseen intervals from a familiar source, not a new population.

In IINA 1.5.2 on macOS 26.5.1 (Apple M5), load a fresh local MKV per trial with a 480-pixel-wide video track and mono 16 kHz PCM. Pause playback, use automatic detection with verified TinyLID, leave the source blank and select Apple transcription. To score the original words before translation, select a local text worker with this body and a target outside the sample languages. Do not send private media to a remote worker.

```python
import json
import sys

for line in sys.stdin:
    request = json.loads(line)
    print(json.dumps({"text": request["source"] + " " + request["text"]}), flush=True)
```

Poll the dedicated mpv IPC socket every 45 ms for the selected final SRT belonging to the input. Strip the language prefix on each cue, join the text and score against the source captions. A missing track after 3.5 seconds counts as a failure and all reference units as deletions. Track success requires the correct source prefix. A missing result alone cannot distinguish misclassification from a transcription failure. The independent detector runs supply that distinction. Use the elapsed time from load request to final track selection, including startup, decoding, recognition and the test worker. Exclude failed loads from latency. This timing does not measure Apple Translation. Compare matched successes separately to distinguish recovered clips from transcription changes. Run the timed passes without other model experiments.

## Detection checks

A separate English run with Apple detection alone recovered four of the six misses (24/30 to 28/30). The remaining errors were a solo clip and one diner clip, both classified as Korean. With verified TinyLID and Apple recognition, all 30 English player tests returned English after the change. The standalone TinyLID weights have not changed. This result depends on installed Apple models and should not be generalized to machines without those models.

## IINA results

The [per-clip counts and timings](dialogue.csv) contain no media or transcripts. The language columns come from the worker output. A dash means no selected result. Times are milliseconds to a selected final track. A change in file opening time, system load or the number of cues can affect latency, so a single timed pass per build does not establish a speedup on other machines.

| Set | Correct tracks | WER (%) | CER (%) | Median ms |
|---|---|---|---|---|
| Original 120 | 114/120 to 120/120 | 30.20 to 27.60 | 30.02 to 25.46 | 913 to 840 |
| en | 24/30 to 30/30 | 57.59 to 48.33 | 49.08 to 38.39 | 933 to 881 |
| ko | 30/30 to 30/30 | 37.46 to 39.13 | 24.41 to 24.16 | 932 to 790 |
| ja | 30/30 to 30/30 | 19.04 to 17.51 | 17.17 to 16.25 | 952 to 789 |
| zh | 30/30 to 30/30 | 15.75 to 15.75 | 11.75 to 11.64 | 796 to 881 |
| solo | 40/40 to 40/40 | 18.66 to 18.66 | 11.03 to 10.62 | 958 to 820 |
| talk | 37/40 to 40/40 | 31.90 to 28.20 | 34.79 to 28.44 | 888 to 884 |
| music | 37/40 to 40/40 | 36.58 to 33.25 | 39.69 to 33.75 | 906 to 839 |
| all matched | 114/114 to 114/114 | 26.44 to 26.15 | 24.31 to 23.66 | 913 to 831 |
| talk matched | 37/37 to 37/37 | 26.85 to 26.85 | 27.21 to 26.80 | 888 to 837 |
| music matched | 37/37 to 37/37 | 31.88 to 31.08 | 32.67 to 31.57 | 906 to 807 |
| Later interview | 15/16 to 16/16 | 26.14 to 21.90 | 21.16 to 17.37 | 783 to 962 |
| Later matched | 15/15 to 15/15 | 23.13 to 21.77 | 18.70 to 17.22 | 783 to 936 |

The main gain was recovering missing subtitles. Over the 114 originally successful clips, WER fell by 0.29 percentage points and CER by 0.65 points. The six recovered tracks took 934 to 2708 ms. Do not interpret the overall median as a guarantee for low-confidence audio. In the later interview set the standalone detector labelled one music mix as Dutch. The assisted path recovered English, but the median rose by 179 ms.

The aggregate hides tradeoffs. Korean WER increased by 1.67 points even though CER fell slightly. Four of the five net extra word edits came from a single solo clip where normalized characters were identical and only spacing changed. Mandarin latency increased by 85 ms. English diner clips with added music still had 68.00% WER. These results cover two English sources and paired mixes, not independent evidence across accents, environments or music genres.

## 1.3.1 notice verification

With the normal Apple translator restored and Korean selected, 1.3.0 generated and displayed Korean subtitles on the six recovered diner clips. The player could replace the completion message with its own subtitle selection notice. In 1.3.1, the plugin waits 500 ms after attaching the subtitle before showing completion and cancels a pending notice on a file change. This delay does not block displaying subtitles. The packaged native executable is byte-identical to 1.3.0. The full timed comparison above used 1.3.0, not a second timed pass of the UI patch.

Verified on screen in IINA 1.5.2 with the Japanese interview and English diner footage. The English test showed the detected language, translated text, the native track notice and then the completion count. IINA truncates the middle of long notices in small windows. All 22 plugin tests and 14 package integration tests passed.
