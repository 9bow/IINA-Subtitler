# Quiet or noisy openings

Previously, the first detected speech in the first usable decoder window determined the language of the entire job. This could select a missing speech model or skip translation when the guess matched the target. The existing gain retry helped find speech boundaries but passed the original quiet samples to language identification.

The helper now checks the following before recording the source or declaring a target match.

- A clip under three seconds or below 0.02 RMS (about -34 dBFS) gets a second sample if one is available. Below 0.01 RMS (about -40 dBFS), the detector aims for 0.025 RMS with gain limited to 128 and samples clamped to the input range. The gain does not affect playback or the audio sent for transcription.
- For other clips, a confident first guess returns immediately. A failed or uncertain result can trigger the same check. Thresholds are 0.50 for TinyLID and 0.65 for the adjusted Apple score. Apple confirmation of an unavailable TinyLID language uses the Apple score.
- The helper peeks at up to two additional 12-second windows from the current unprocessed gap. It does not wait for playback to advance. Only a sufficiently long and audible sample with a confident result can replace the opening. Without such a result it keeps the original decision or tries the gain-adjusted opening. If neither works, normal detection errors still apply.
- The read uses the existing decoder buffer. It does not consume the preview, create cues, or mark it complete. A pending seek is checked again before saving the decision. An explicit spoken language or a checkpoint with a known language bypasses detection.

## Initial helper validation (0.01 RMS confirmation threshold)

Compare the packaged 1.3.1 helper and a local universal build with Apple Speech and Apple Translation targeting Korean. Run each input twice per build, once with Apple detection and once with automatic detection and a verified TinyLID. Alternate build order across inputs. Use separate output and checkpoint paths for each job. This measures the native helper, not IINA window or rendering time.

The 12 inputs use mono 16 kHz PCM from [an interview](https://commons.wikimedia.org/?curid=54292080) and [a diner visit](https://commons.wikimedia.org/?curid=53786256). Use interview seconds 12-18 as the main opening and seconds 25-32 as the clearer follow-up starting at 13 seconds. Peak-normalize each excerpt to 0.86 before mixing. The conditions are:

- Clean, gain 0.002, gain 0.00045, and gain 0.00045 with one 0.9 impulse at sample 200.
- First 625 ms, and first 1250 ms at gain 0.005.
- Gain 0.04 plus a 90 Hz sine of amplitude 0.035, and gain 0.06 plus white noise with standard deviation 0.009 (NumPy default_rng seed 1).
- Diner seconds 0-6, 30-37 and 49-55 as openings.
- A six-second control with gain 0.002 and no later audio.

Except for the short control, each file lasts 21 seconds. Count a correct run only when the reported source is English and a Korean SRT is produced. Failures and wrong source languages count as misses. Compare time from process launch to the first published subtitle on paired successes only, polling at 15 ms intervals. These are repeated English excerpts under controlled conditions, not independent language samples.

| Mode | 1.3.1 correct | Updated correct | Paired first subtitle median, 1.3.1 | Updated median |
|---|---:|---:|---:|---:|
| Automatic | 8/12 | 12/12 | 1134 ms | 1195 ms |
| Apple | 10/12 | 12/12 | 1632 ms | 2378 ms |
| Combined | 18/24 | 24/24 | 1422 ms | 1523 ms |

Automatic detection previously selected unsupported or missing recognizers on the short quiet, impulse, extremely quiet and white noise inputs. Apple misidentified the impulse and white noise cases as Chinese and Japanese. The six recovered jobs published their first subtitle in a median of 1224 ms. The second check can add latency, particularly when Apple must compare installed languages twice. The figures are single paired observations per condition on this Mac. They do not measure transcript or translation fidelity.

The local universal package also passed 15 integration tests including a quiet opening followed by speech at 14.5 seconds, matching-language skipping, seeking and interrupted job recovery. The new deterministic tests cover the early return on clear audio, a failed first detector, unreliable previews and a short recording with no more speech.

## IINA 1.3.2 playback validation

Use IINA 1.5.2 on macOS 26.5.1 with automatic detection (verified TinyLID installed) and Apple Speech. Take one 24-second excerpt per language from Wikimedia Commons, starting at [Korean 30 s](https://commons.wikimedia.org/?curid=165072914), [Japanese 42 s](https://commons.wikimedia.org/?curid=153435937), [Mandarin 1 s](https://commons.wikimedia.org/?curid=101213728) and [English 12 s](https://commons.wikimedia.org/?curid=54292080). Encode as H.264 with mono 16 kHz PCM, peak-normalized to 0.86. Leave the last 12 seconds unchanged. Test five openings per source:

- Unmodified control.
- Gain 0.002.
- Gain 0.00045 with a single 0.9 impulse at sample 200.
- Gain 0.04 plus a 90 Hz tone at amplitude 0.035.
- Gain 0.06 plus Gaussian white noise with standard deviation 0.009 (NumPy default_rng seed 1).

Use fresh paths for each run. First set a fifth target language and use a local test translator that prefixes the detected source code to the transcript. The initial candidate got 19/20 right. It classified noisy Mandarin as Korean. The first 7.8 seconds of detected speech measured 0.01295 RMS, above the old confirmation threshold, while the next sample measured 0.138 RMS. Raising the confirmation threshold to 0.02 independently of gain recovered Mandarin without amplifying that noise.

The final candidate identified all 20 inputs correctly (5/5 per language). All 92 test cues matched the selected track at their midpoints after seeking. These checks compare the player's subtitle text against the generated SRT. They do not measure word accuracy. With the extreme impulse test, first cues started at 8.25 s (Japanese), 11.7 s (Mandarin), 11.9 s (English) and 12.5 s (Korean). Correct identification does not recover every word buried in noise.

Repeat with Apple Translation targeting Korean. All 15 foreign-language files produced Korean SRTs. All 64 cue midpoints matched on seek, including four cues for the noisy Mandarin case. The five Korean files produced no subtitle or selected track during six seconds of observation each. Among translated files the median time from loading the file to selecting the first generated track was 1.548 s and to selecting the final track was 2.576 s (70 ms polling, paused playback with null audio output). These single runs on four source excerpts measure track availability, not translation fidelity or accuracy on unseen videos.

## IINA 1.3.3 transcription comparison

A single loud sample previously disabled a gain retry for the entire gap. Even without the click, the retry was capped at 16x and only helped segmentation. Apple Speech still received the faint input. In 1.3.3 the helper inspects consecutive 250 ms blocks at the start of each decoder window. It stops at sustained normal audio. In a sufficiently long faint prefix it blanks isolated excursions above 0.005 spanning at most 2 ms per block, then applies one gain capped at 1024x with a peak target of 0.35. At least one second and a residual peak of at least 0.0001 are required. SoundAnalysis and built-in recognizers use the repaired samples. Playback, language confidence input and external recognition audio retain their original levels.

Use the four sources above with the [published caption revisions and scoring conventions](speech-comparison.md#protocol). Install each build in IINA 1.5.2. Use automatic detection with TinyLID installed, Apple Speech and a local translator returning the language code and unmodified text. Use a new copy per job, null audio output and paused playback. Poll every 40 ms for selected generated tracks. Time from the file load request to first selection and final selection, including decoding, language detection, the local worker and IINA. These are single runs per condition with 1.3.2 first. Cache warmth and system load can affect latency.

For each language use six 24-second variants. Four use the previous continuous excerpts with clean audio, gain 0.00045 alone, and gains 0.00045 and 0.002 with a click. For the two scored variants align the start with a caption and silence the interval between the last reference cue and second 12 to avoid scoring partial words. Use normal level and gain 0.00045 with a 0.9 impulse at sample 200. In each case peak-normalize the 24 seconds to 0.86 before applying changes to the first 12 seconds, then encode mono 16 kHz PCM16. Score cues with midpoint before 12 seconds. Missing text counts as deletions. Pool edit counts over 80 reference words and 221 characters. Captions may differ from actual speech, including spacing and fillers.

### Caption-aligned faint speech with a click

Times are in seconds. The source interval identifies the scored captions. First track measures elapsed time from loading the file, including cases where the old build initially selected a subtitle for later speech.

| Language | Source interval | WER 1.3.2 / 1.3.3 | CER 1.3.2 / 1.3.3 | First track 1.3.2 / 1.3.3 | Final track 1.3.2 / 1.3.3 |
|---|---|---|---|---|---|
| Korean | 30-41.8 | 100 / 45.45% | 100 / 8.33% | 2.113 / 2.258 | 2.471 / 3.600 |
| Japanese | 41.574-51.785 | 87.10 / 12.90% | 85.71 / 15.87% | 1.451 / 1.444 | 2.337 / 2.266 |
| Mandarin | 1-11.95 | 100 / 0% | 100 / 0% | 1.265 / 1.887 | 1.486 / 2.923 |
| English | 12.979-22.822 | 90.48 / 42.86% | 84.44 / 33.33% | 2.670 / 1.912 | 3.852 / 3.479 |
| Pooled errors and median times | | 92.50 / 22.50% | 89.59 / 19.46% | 1.782 / 1.900 | 2.404 / 3.201 |

Word edits fell from 74 to 18 and character edits from 198 to 43. Korean spacing affects WER. English still had 30 character edits out of 90. The normal-level aligned control scored 9 word edits and 14 character edits in both builds. All eight normal-level outputs matched exactly across builds.

### Continuous playback excerpts

On the original extreme click examples, the first subtitle moved from 12.5 to 0.4 seconds into the Korean clip, 8.25 to 0 in Japanese, 11.7 to 0 in Mandarin and 11.9 to 0.2 in English. Removing only the click in 1.3.2 gave first cues at 0.6, 0.724, 0.4 and 6 seconds respectively. All 24 inputs per build had the expected source language, ordered non-overlapping cues and identical input bytes across versions. Across the full set the first selected track median went from 1.716 to 1.919 seconds and final selection from 2.667 to 3.120 seconds. The extra work includes previously omitted speech. Timing also varied on unchanged controls, so this comparison cannot isolate the cost of the filter. These four speakers and controlled impulses do not establish performance on sustained noise or all microphones.

After restoring Apple Translation and Korean subtitles, both extreme click variants for Japanese, Mandarin and English produced a Korean first cue starting within 0.4 seconds of the beginning of the video. Neither Korean variant generated a subtitle during six seconds of observation per file.
