# Validation and engine choice

See the [Japanese and Mandarin video tests](ja-zh.md) for the 1.1.1 Korean subtitle results.

The [English-to-Korean comparison](translation.md) covers Apple Translation strategies, MLX models and the 1.0.2 changes. The four-language checks below cover 1.1.0.

Apple Speech is the default. It had the lowest Korean error rates in this sample. For Mandarin, Apple and MLX Turbo differed by 0.11 percentage points in character error rate (CER), and Apple finished a typical warm clip about 2.8 times faster. MLX Turbo had better English word error rate (WER) and Japanese CER, with higher latency. MLX Base was the fastest warm engine with larger error rates, particularly outside English.

The rule used before measuring was to prefer speed when all applicable error rates differed by at most one absolute percentage point. This is a practical threshold. No statistical equivalence test was performed. There is one default across languages. The plugin lets the user choose a different engine.

## Four-language checks

The 1.1.0 tests used English, Korean, Japanese and Mandarin recordings from the [pinned FLEURS test set](https://huggingface.co/datasets/google/fleurs/tree/70bb2e84b976b7e960aa89f1c648e09c59f894dd). Each 16-second MKV contained the first two distinct recordings between 3 and 6.8 seconds for one language, with one second of leading silence per eight-second slot. FFmpeg wrote mono 16 kHz PCM without language tags. The audio and reference transcripts stay out of the repository.

We unpacked the installer, ran the helper with Apple Speech and tested every combination of the four spoken languages and five subtitle choices. English, Japanese and Korean each have four translation targets, including both Chinese scripts. Mandarin has three. Matching speech returned `same` without an SRT in all five cases per engine, including both Chinese targets for Mandarin. The 15 translated files per engine each contained two ordered, non-overlapping cues in the expected writing system. We inspected the Chinese outputs separately for Simplified and Traditional characters. The optional MLX run used the [HY-MT 1.5 7B worker](engines.md#mlx-translation-on-apple-silicon). The other MLX snapshots were evaluated for English to Korean only.

| Translation engine | Files with two cues | Same-language skips | Median helper time per 16-second file |
| --- | ---: | ---: | ---: |
| Apple Translation | 15/15 | 5/5 | 0.881 s |
| MLX HY-MT 1.5 7B 4-bit | 15/15 | 5/5 | 6.522 s |

The median covers one run of each translated pair, from starting the helper to process exit. It includes decoding, detection, transcription, translation, output and starting a fresh external model process for each MLX video. It excludes the five skips and IINA display time. IINA was playing an already subtitled video during the final helper run. An earlier build before the seek fix gave 0.794 s and 4.325 s respectively. All 30 translated texts per engine matched between runs. These are short-file timings on a single Mac and vary with system load. The [larger English-to-Korean comparison](translation.md) measures translation separately.

These short runs check routing, output and timing. They cannot establish equivalent translation quality. For example, Apple Speech misheard the Korean word for "today" as "one day". HY-MT rendered cabbage as onion in a Traditional Chinese cue. In an early Japanese run, loud speech hid the beginning of a quieter speaker's next sentence across a 12-second boundary. Retrying quiet gaps, joining adjacent detections and retaining context at the boundary restored the missing reference to a yacht on islands and lakes. Five 36-second controls containing silence, white noise, pink noise, brown noise or a constant tone produced no captions.

During a separate repeat before the retry change, one call returned Apple's generic "Unable to Translate" diagnostic. The same input worked on repeat. This message alone does not identify the underlying error. The helper now creates one fresh session for the same cue only for [TranslationError.internalError](https://developer.apple.com/documentation/translation/translationerror/internalerror). Missing packs and unsupported languages have separate instructions. A persistent error leaves the cue unfinished. A test with injected errors verified two attempts for an internal failure and one for unsupported languages, missing assets and cancellation.

The settings test used a temporary WebKit host with a simulated IINA preferences bridge at widths 290, 320, 380, 480 and 560 pixels. We checked all four interfaces, preservation of a saved `fr-CA` target, both Chinese targets, the system default and external worker warnings. The JavaScript tests compare all settings, player strings and Swift failure templates with the translation catalog, including numbered placeholders. They switch languages during an active job and verify that its request remains unchanged. A JavaScriptCore host loaded the packaged scripts and checked all four menu languages and the English fallback.

To repeat, install the four speech and translation languages and run the following from the checkout. The second helper run needs a local MLX launcher. Inspect the printed captions for meaning and script. The automated checks verify timing, cue count, skips and broad character ranges.

```sh
root="$PWD"
work=$(mktemp -d /private/tmp/subtitler-languages.XXXXXXXX)
unzip -q dist/IINA-Subtitler.iinaplgz -d "$work/plugin"
cd "$work"
python3 "$root/Tests/Benchmark/fleurs.py" --languages
python3 "$root/Tests/Benchmark/languages.py" "$work/plugin/bin/subtitler"
python3 "$root/Tests/Benchmark/languages.py" "$work/plugin/bin/subtitler" --worker /absolute/path/to/run-hy-mt-7b
```

### Installed IINA 1.5.2

We installed the 1.1.0 package on the M5 Mac and switched the interface to Korean, Japanese, Simplified Chinese and English in IINA. The settings labels, four plugin menu items and progress messages changed without restarting the app. We also selected Traditional Chinese subtitles while keeping the interface in Simplified Chinese. Automatic processing, both Apple engines and an empty output path survived the update. The last check used Korean for both the interface and subtitles.

For the final build we opened a fresh copy of each 16-second video for each target in one running IINA window with null audio output. We paused each file and polled [mpv JSON IPC](https://mpv.io/manual/stable/#json-ipc) at about 60 ms intervals. In all 15 translated cases the player selected the finished SRT and the work file was gone. The median time from the load command to selection was 1.154 s (range 0.918 to 1.497 s). It excludes app startup and display refresh. Seeking to each cue's midpoint gave matching player text for 30/30 cues after removing whitespace. All five same-language cases had no SRT and no selected subtitle after three seconds.

We also repeated the English recording ten times in a 160-second video. Seeking to 122 s landed inside a negative statement. An early build split it into two translations and lost the negation in the second. The helper now looks back up to eight seconds, stopping at the last completed interval. It keeps the detected phrase crossing the new position and leaves previous phrases for later. In a separate check, all 14 starting positions in the 16-second video gave the same two translated texts as the uninterrupted run.

In IINA, we sought to 122 s during generation and quit once the current phrase appeared. The work file retained four cues starting at 1.31, 9.43, 17.37 and 121.20 s. A new IINA instance opened the same video and preserved all four times and texts. The complete file had 20 ordered cues with no overlaps and no work file left. The passage at 121.20 to 125.08 s retained the negation in one cue. All 20 texts matched the uninterrupted short reference, and IINA reported the expected subtitle at each midpoint.

In another MKV we deliberately labeled Korean speech as English and English speech as Korean. We selected the Korean track, the English track and then a silent track. IINA skipped Korean, generated Korean subtitles for English and deselected the work track on silence. Switching files and renaming the original on the same volume preserved five cues. Reopening the renamed video and selecting English completed all 20 cues under the new name. The old work file stayed in place. Selecting an external Japanese track gave the same two Korean cues as the Japanese test video. Selecting English again reused the finished file without changing its modification time.

We exported the tested source from Git and rebuilt with a fresh compiler cache and the three checksum-verified dependencies. All nine files inside the package matched the installed build's archive byte for byte. The release archive SHA-256 is `57c05ccb30364d22f253e08c511f01f1ac79a51afc578bf5db009d0aae195e9d`.

### English address in 1.1.0

We used the [September 26, 2009 weekly address](https://commons.wikimedia.org/wiki/File:2009-09-26_President_Obama%27s_Weekly_Address.ogv) and the [92 English subtitle intervals](https://commons.wikimedia.org/wiki/TimedText:2009-09-26_President_Obama%27s_Weekly_Address.ogv.en.srt). IINA selected audio stream 2 in the original 287.104-second file. All 92 intervals overlapped at least one of the 52 Korean cues. The median fraction of each reference interval covered by a Korean cue was 96.6%. The 1.0.2 output had 53 cues and 95.1% median coverage. Grouping changed, particularly around 01:57. Coverage measures timing. Apple Translation still rendered both booms and busts as booms around 00:45.

We opened two fresh copies in a running IINA instance at 1x with Apple Speech and Apple Translation. Both SRTs were byte-identical. The track times start at the file load request. The text delay starts at each cue's scheduled start on the playback timeline and ends at the first matching player text within its interval. We polled about every 44 to 47 ms through the final cue. These are player observations and include sampling delay. They exclude display hardware latency.

| Run | First work track | Final track | Cues observed | First cue delay | Median delay | Max delay | Over 150 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Other tests during playback | 1.223 s | 11.302 s | 52/52 | 37 ms | 108 ms | 227 ms | 10 |
| Playback alone | 1.087 s | 11.394 s | 52/52 | 3 ms | 20 ms | 63 ms | 0 |

In the first run, other benchmarks started after IINA selected the final SRT. All ten late observations came after that selection. We rounded the delay to microseconds before applying the strict threshold, so one cue at exactly 150 ms did not count as late. The first run also had a different cache history. Two runs cannot isolate the cause of the difference.

For a separate transcription check we ran the same audio through each package using a local echo worker in place of translation. We removed the initial speaker label from the reference, joined each transcript in time order and applied [the same normalization](../Tests/Benchmark/score.py) as for the clip tests. The reference contained 770 words and 3,840 non-space characters. The results describe a single speaker and include differences in number formatting.

| Package | Speech engine | WER | CER |
| --- | --- | ---: | ---: |
| 1.0.2 | Apple Speech | 1.69% | 0.29% |
| 1.1.0 | Apple Speech | 1.56% | 0.21% |
| 1.1.0 | Whisper Base Q8 | 1.30% | 0.21% |

We then ran four pairs of 1.1.0 jobs with alternating engine order and a fresh output directory each time. The median elapsed time for the address was 8.262 s with Apple Speech and 4.333 s with Whisper Base Q8. These timings include the helper, decoding, speech detection, language identification, transcription, echo worker and SRT output. Each engine reproduced its own transcript and timestamps on every run. Whisper was faster and similarly accurate on this address.

The result changed on the 120 English recordings in the next section. With the same helper and audio, Whisper Base Q8 had 11.25% WER and 5.29% CER. Apple Speech had 7.65% WER and 3.72% CER. Both differences exceed the one-point threshold, so we kept Apple Speech as the default. Whisper Base remains selectable for users who prefer it.

### Recognition across detection windows

For a separate end-to-end transcription check we ran 1.0.2 and 1.1.0 with the latter carrying 350 ms of onset context across detection windows. Each language had 60 recordings from the FLEURS test split and 60 more from the dev split. We compared the first split while adjusting boundaries, then checked the chosen setting on the second split. Every recording had at least one cue in both runs. The helper extracted from the final installer reproduced all 480 transcripts from the 350 ms trial. Lower error rates are better.

| Language and metric | Test, 1.0.2 | Test, 1.1.0 | Dev, 1.0.2 | Dev, 1.1.0 | Combined, 1.0.2 | Combined, 1.1.0 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| English WER | 9.15% | 7.36% | 11.22% | 7.94% | 10.18% | 7.65% |
| English CER | 4.61% | 3.56% | 6.46% | 3.88% | 5.53% | 3.72% |
| Korean WER | 13.33% | 13.33% | 16.86% | 17.16% | 15.08% | 15.23% |
| Korean CER | 5.52% | 5.39% | 5.31% | 5.35% | 5.42% | 5.37% |
| Japanese CER | 7.83% | 7.83% | 5.23% | 5.23% | 6.54% | 6.54% |
| Mandarin CER | 8.26% | 8.53% | 8.11% | 8.17% | 8.18% | 8.35% |

The largest improvement was in English. Some individual utterances lost accuracy, and the pooled Mandarin CER and Korean WER rose slightly. We kept the 350 ms context because it recovered the quiet Japanese example, improved English on both splits and kept every other change within one percentage point. The split comparison is descriptive. A clip can contain multiple cues, and number formatting can change the edit count.

To reproduce the inputs, use `fleurs.py` and `fleurs.py --split dev` in separate directories. For each language and split, concatenate the 60 clips into one MKV with 14-second slots. Each slot starts with one second of silence and ends with zero padding. Use 16 kHz mono PCM and run Apple Speech with a local echo worker (`/bin/cat`) for translation. This preserves the source text. Choose English as the target for Korean speech and Korean for the other tracks. Assign SRT cues to slots by midpoint, join each slot's text with spaces and apply [the scoring functions](../Tests/Benchmark/score.py). Combined scores divide total edits by total reference words or characters across both splits.

## Speech recognition measurements

The machine was an Apple M5 running macOS 26.5.1. The sample contains 240 clips from the [FLEURS](https://huggingface.co/datasets/google/fleurs) test split, 60 per language, with 2,209.34 seconds of speech recordings. The selection used the first distinct prompt IDs with durations from 3 to 12 seconds in each pinned test archive. Recordings were decoded to mono 16 kHz Float32. The data is by the [FLEURS authors](https://arxiv.org/abs/2205.12446), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Audio and reference text are not distributed here.

The engines ran sequentially with the same source language and input clips. The measurements isolate transcription, excluding FFmpeg, VAD, language detection and translation. Both MLX models ran in a persistent Python worker, including the cost of local communication. This measures these configurations on this machine. Different models, quantization and runtimes prevent attributing the difference to MLX alone.

| Language | Engine | WER (%) | CER (%) | Restart (ms) | Warm (ms) | Warm RTF |
|---|---|---:|---:|---:|---:|---:|
| English | Apple Speech | 7.61 | 3.75 | 217 | 164 | 0.0194 |
| English | whisper.cpp Base Q8 | 9.50 | 4.55 | 152 | 67 | 0.0081 |
| English | MLX Base | 10.44 | 4.82 | 665 | 52 | 0.0063 |
| English | MLX Turbo Q4 | 5.39 | 2.52 | 996 | 316 | 0.0379 |
| Korean | Apple Speech | 13.62 | 5.52 | 169 | 104 | 0.0106 |
| Korean | whisper.cpp Base Q8 | 29.28 | 12.37 | 169 | 79 | 0.0080 |
| Korean | MLX Base | 30.14 | 13.51 | 699 | 70 | 0.0070 |
| Korean | MLX Turbo Q4 | 14.93 | 5.98 | 1076 | 332 | 0.0339 |
| Japanese | Apple Speech | - | 7.09 | 177 | 121 | 0.0119 |
| Japanese | whisper.cpp Base Q8 | - | 24.21 | 182 | 86 | 0.0083 |
| Japanese | MLX Base | - | 23.90 | 683 | 73 | 0.0072 |
| Japanese | MLX Turbo Q4 | - | 4.80 | 1035 | 340 | 0.0335 |
| Mandarin | Apple Speech | - | 8.31 | 169 | 119 | 0.0138 |
| Mandarin | whisper.cpp Base Q8 | - | 36.80 | 149 | 77 | 0.0093 |
| Mandarin | MLX Base | - | 33.41 | 654 | 63 | 0.0076 |
| Mandarin | MLX Turbo Q4 | - | 8.20 | 1038 | 336 | 0.0399 |

- WER and CER are summed Levenshtein edit distances divided by total reference length. Scoring applies Unicode NFKC and case folding, keeping letters, marks, numbers and spaces. WER uses whitespace tokens, so Korean spacing counts. CER ignores spaces. Japanese and Mandarin are scored by CER because word boundaries cannot reliably be read from spaces. There is no numeric spelling or script conversion.
- Restart is the median time to transcribe the first clip across three fresh processes after previous runs. Warm is the median for clips 2 through 60 in one process. The real-time factor (RTF) is total processing time divided by total audio duration for those 59 clips. Lower is better. The very first English MLX Base call took 33.65 seconds, including initial Python and model setup. Startup is highly cache dependent.
- Silero VAD followed by Whisper language detection matched the reference language for 60/60 clips in each language. Repeating the check with the 1.1.0 detector yielded the same 240/240 result. The clips are short, single-language read speech. This result does not estimate accuracy for multilingual movies, music, very short introductions or noisy dialogue. Translation quality is outside the scope of WER and CER.

## IINA playback and Korean translation

IINA 1.5.2 ran the local 1.0.0 build and then the [1.0.1 release](https://github.com/9bow/IINA-Subtitler/releases/tag/v1.0.1) on the same Mac. The update retained automatic processing, target `ko`, Apple Speech, Apple Translation and the default output folder. Both architectures passed signature verification. The installer downloaded from the private release matched the installed package by SHA-256. Building from a fresh export of the tag reproduced all eight files inside the archive.

### Installed release 1.0.1

Fresh copies of the three English videos had no subtitle track or sidecar. They were opened one at a time in a running IINA instance via [mpv's JSON IPC](https://mpv.io/manual/stable/#json-ipc) on a private local socket. The models were warm. Times run from the load request to observing the selected subtitle track, polled every 40 ms. They exclude application startup and screen refresh. These single observations are sensitive to cache state and system load.

| Video | Duration | First work track | Completed track | Korean cues |
|---|---:|---:|---:|---:|
| Weekly address | 4:47 | 1.17 s | 11.39 s | 53 |
| FLEURS batch 1 | 12:00 | 0.84 s | 15.24 s | 65 |
| FLEURS batch 2 | 12:00 | 0.80 s | 15.41 s | 73 |

All three SRTs matched the 1.0.1 helper output byte for byte. The player's selected text matched the corresponding SRT at 13.93, 15.88 and 27.73 seconds respectively. The two FLEURS files covered 120/120 prompts. The scores below were reproduced from the installed plugin's output.

### Initial build 1.0.0

The two Korean SRTs matched the same version's direct helper output byte for byte. The subtitle text and the selected track were also checked in the player.

| Video | Duration | First work file | Final file | Korean cues |
|---|---:|---:|---:|---:|
| [Weekly address, September 26, 2009](https://commons.wikimedia.org/wiki/File:2009-09-26_President_Obama%27s_Weekly_Address.ogv) | 4:47 | 8.67 s | 20.83 s | 71 |
| FLEURS batch 1 | 12:00 | 1.25 s | 16.64 s | 76 |

Times run from opening the file to the SRT write, with a 25 ms observer. The first run took longer than the 5.53 s start of its first cue. Seeking to 01:18 displayed the Korean amount corresponding to 300 billion US dollars. Each of the 92 [English reference intervals](https://commons.wikimedia.org/wiki/TimedText:2009-09-26_President_Obama%27s_Weekly_Address.ogv.en.srt) intersected at least one Korean cue. The median fraction of a reference interval covered was 92.9%. Coverage measures timing only. For instance, the translation around 00:48 lost the distinction between booms and busts.

### Selected audio track

A two-minute MKV contained Korean speech labeled English, English speech labeled Korean and a silent track. In both versions the Korean and silent tracks produced no SRT. Selecting English produced 13 cues with 1.0.0 and 11 with 1.0.1. All matched their respective single-track translations. Returning to Korean deselected the generated subtitle.

Reopening that MKV with 1.0.0 exposed a problem. IINA selected the sibling SRT for the English track while playing Korean. Version 1.0.1 checks the video path and generated filename during startup. On reopening the same MKV in a fresh IINA instance with 1.0.1, the player selected that SRT at 0.683 s and the plugin deselected it at 0.684 s. Manual selection still worked. Switching to English restored the saved file with its original modification time and SHA-256 digest. Switching to silence removed the active subtitle.

### Translation quality

Two separate 12-minute videos used 120 English read-speech recordings with parallel Korean references from FLEURS. The sample takes the first 120 distinct English test prompt IDs with Korean text and 3 to 10 seconds of audio. Each 12-second slot starts with one second of silence. Each prediction concatenates the cues whose midpoints fall inside that slot. The metric is corpus [chrF++](https://github.com/mjpost/sacrebleu) with one Korean reference per prompt, character order 6, word order 2 and beta 2. A higher score indicates a closer text match. The score is not a percentage of correct translations. Both batches were used to compare segmentation choices, so these are development results.

| Packaged helper | Batch 1 chrF++ | Batch 2 chrF++ | Prompts with subtitles | Cues per batch |
|---|---:|---:|---:|---:|
| 1.0.0 | 29.53 | 32.82 | 120/120 | 76, 90 |
| 1.0.1 | 32.75 | 34.68 | 120/120 | 65, 73 |

Version 1.0.1 joins brief pauses within a phrase and adds bounded audio context for both built-in recognizers. A longer nine-second merge limit yielded 32.72 and 35.07, but increased the median length of the address subtitles from 45 to 56 characters. We chose the 7.2-second merge limit for readability. The address produced 53 Korean cues with 95.1% median interval coverage. The error at 00:48 remained. All three 1.0.1 files had ordered, non-overlapping cues. The release helper took 18.21 s for the address and 16.22 s and 16.65 s for the two batches. These single runs exclude IINA startup and rendering.

For a separate speech check, a local translation worker returned the English transcription unchanged. This includes FFmpeg decoding, VAD, language detection, transcription and SRT persistence. We grouped the resulting cues by midpoint as above, then computed WER and CER over all 120 prompts. The figures differ from the isolated clip measurements because they include segmentation and sample a different set of recordings.

| Helper | Speech engine | WER (%) | CER (%) |
|---|---|---:|---:|
| 1.0.0 | Apple Speech | 11.45 | 6.63 |
| 1.0.1 | Apple Speech | 8.24 | 4.11 |
| 1.0.1 | Whisper Base Q8 | 11.68 | 6.03 |

The bundled Whisper model was faster, but its WER and CER were both more than one percentage point above Apple's on this sample. Giving Whisper the same bounded audio context improved its WER from 14.03% to 11.68% and its CER from 8.57% to 6.03%.

### Seeking and recovery

The longer test used a 47:50 MKV with ten 287-second copies of the address. This repeats the same content to test the timeline. Each version used a fresh file identity. All comparisons of saved cues use exact start time, end time and text. Sequential SRT numbers can change as gaps are filled.

**Installed 1.0.1.** Seeking to 33:30 produced a cue at 33:34.54 after about 0.60 s. Terminating the test instance left 111 cues. A fresh IINA instance selected the saved work track by 0.79 s and filled the first gap from 04:05.91. A backward seek to 15:40 produced a cue at 15:40.16 after about 0.58 s. The second exit left 262 cues.

The next instance restored 262 cues, continued at 10:07.64 and selected the finished SRT after 52.54 s. All **516** final cues contained Korean, including every cue from both stops. No duplicate entries, overlaps or work files remained. All 920 reference intervals intersected a cue, with 95.45% median time coverage. Playback at 15:42.53 matched the saved text before and after completion. Opening the finished video in another fresh instance selected the completed file by 0.72 s without changing its SHA-256 digest or modification time.

**Initial 1.0.0.** In IINA, jumping to 33:30 after 66 captions put the next new section at 33:34.54 within 0.57 s of the jump. Processing returned to the gap near 04:26 after reaching the end. Closing the window left 353 translated cues in the work file.

Two new instances of IINA opened the same file via `iina-cli`. The first restored all 353 cues and continued at 09:39.58 after a speech-free interval. A backward seek to 15:40 produced a cue at 15:40.16 about 0.49 s later. At 15:42.53 the player's subtitle text matched the work file. Terminating that test instance left 465 cues. The next instance restored all 465, filled the earlier gap starting at 11:22.63 and selected the completed SRT after 46.65 s. The work file disappeared. All **703** final cues contained Korean text and retained both sets of saved times and translations. There were no duplicates or overlaps. Each of 920 reference intervals intersected a final cue. The player returned the same text at 15:42.53 before and after completion.

**Independent helper checks.** The 1.0.0 helper reproduced the 353-cue IINA work file byte for byte after the same jump and a forced exit. The next helper process restored those cues in 12 ms, received a backward seek to 15:40 and stopped at 406 cues. The 1.0.1 helper finished that 1.0.0 checkpoint with 626 cues. A separate run using 1.0.1 throughout finished with 518 cues. Both runs preserved every saved cue and intersected all 920 reference intervals, with no overlaps, duplicates or remaining work file. Counts vary with the version's speech grouping and the positions of seeks and interruptions.

### Reproduce the Korean translation comparison

Run these commands from the repository root with Python 3 and FFmpeg (including libx264) available. The script downloads public test data into a new temporary directory.

```sh
root="$PWD"
work=$(mktemp -d /private/tmp/subtitler-ko.XXXXXXXX)
cd "$work"
python3 "$root/Tests/Benchmark/fleurs.py" --translation
python3 -m venv --copies "$work/score"
"$work/score/bin/python" -m pip install sacrebleu==2.5.1
```

In IINA, set the target to `ko`, keep both Apple engines and leave the output directory empty. Open each `batch-*/Reading.mkv` individually and wait for completion. In the same shell, run the scorer.

```sh
"$work/score/bin/python" "$root/Tests/Benchmark/translation.py"
```

Use fresh directories for new runs because the plugin reuses completed subtitle files.

To measure recognition including segmentation, create a fresh pair of videos, keep `ko` as the target, select the speech engine under test and choose **External program / MLX** for translation only. A local echo worker such as `/bin/cat` returns the JSON request with the original English `text` intact. This deliberately produces English test transcripts with a `.ko.srt` filename. Once both files finish, restore **Apple Translation** and run `python3 "$root/Tests/Benchmark/translation.py" --speech` from that test directory.

## Automated and host checks

The fourteen native tests unpack the archive, verify both Mach-O architectures, create temporary multi-track MKVs, and run the packaged helper. The test speech track deliberately carries an incorrect language tag. Tests cover silence, quiet and loud speakers in one window, language matching, seeking during speech and silence, closing and reopening, a same-volume rename, forced termination, a missing temporary SRT, an existing user subtitle, a blocked output path, failure and retry, a short external audio input and actual English-to-Korean inference with both built-in recognizers. The Apple resume test kills the process after a seek and checks that every saved cue survives in the final SRT. With a 22-second audio offset and processing starting at 10 seconds, the first cue fell within 300 ms of the expected time.

JavaScript tests exercise IINA events, subtitle selection and cancellation during rapid track changes and seeks. The tests include a delayed timer registration case modeled on [IINA's timer implementation](https://github.com/iina/iina/blob/v1.5.2/iina/JavascriptPolyfill.swift). Swift checks include 997 nonsequential positions and SRT ordering.

A temporary test host used JavaScriptCore, the 1.0.0 plugin entry and the signed libmpv 0.41.0 from [IINA 1.5.2](https://github.com/iina/iina/releases/tag/v1.5.2). It provided an IINA-style API bridge and real player commands. On a 155-second synthetic local MKV, three fresh output folders gave first-subtitle attachment at 1.083, 0.555 and 0.574 seconds after opening. The full SRT was attached at 5.625, 5.244 and 5.124 seconds. A separate earlier cold run on another clip took 5.56 seconds to attach its first cue. The timings end when mpv attaches the track. Display refresh latency was outside the measurement. The test also queried the selected subtitle text at three seconds.

The same host ran the packaged plugin on a 90-minute MKV containing 540 repetitions of synthetic English speech separated by silence. With Apple Speech and Apple Translation, the first Korean work file was attached at 1.355 seconds. The final track was attached at 187.795 seconds. All 540 speech intervals had captions. The 1,545 cues were sequential, contained Korean, and had no overlaps. Compared with the decoded audio boundaries from FFmpeg silencedetect at -50 dB with 650 ms minimum silence, the first cue of each interval started 72 to 101 ms early and the last ended 126 to 165 ms late. This includes intentional speech padding. The repeated audio tests long timelines and recovery of the correct timestamps. Processing times depend on speech density, content, model state and hardware.

On a separate 33-second clip, the packaged helper also produced Korean SRTs using built-in Whisper, MLX Base and MLX Turbo as the speech engine, each paired with Apple Translation.

A WebKit test checked the settings at 290, 340, 430 and 520 pixels in width, including light and dark appearances and switching to external engines. Intel execution, downloading missing Apple packs and dialogue with overlapping speakers remain unverified.

## Reproduce the comparison

Build with `scripts/build.sh`. Prepare two [MLX workers](engines.md) with the following model snapshots and set `BASE_WORKER` and `TURBO_WORKER` to the absolute launcher paths.

- [MLX Whisper Base](https://huggingface.co/mlx-community/whisper-base-mlx/tree/1e3e249fb8d01c655324bd6841b1deadffd6d04c)
- [MLX Whisper Large v3 Turbo Q4](https://huggingface.co/mlx-community/whisper-large-v3-turbo-q4/tree/660c343bbf4e52ac257f0b7d952e5388e6f93bef)

Use an Apple Silicon Mac with the corresponding Apple Speech packs installed. Use Python 3.12 with mlx-whisper 0.4.3 and MLX 0.33.0 for the workers. The preparation script downloads public audio locally. It does not send any personal media.

```sh
set -e
root="$PWD"
cache="$root/.build/cache"
framework="$cache/build-apple/whisper.xcframework/macos-arm64_x86_64"
swiftc -O -whole-module-optimization -module-cache-path "$cache/modules" \
  -F "$framework" -framework whisper -Xlinker -rpath -Xlinker "$framework" \
  Sources/Engines.swift Sources/AppleSpeech.swift Sources/Audio.swift Sources/Progress.swift \
  Tests/Benchmark/Measure.swift -o "$cache/measure"
work=$(mktemp -d /private/tmp/subtitler-bench.XXXXXXXX)
cd "$work"
python3 "$root/Tests/Benchmark/fleurs.py"
for lang in en_us ko_kr ja_jp cmn_hans_cn; do
  "$cache/measure" "$lang/clips.json" detect "$cache" > "$lang/detect.jsonl"
  for label in apple whisper mlx turbo; do
    engine="$label"
    worker=""
    if [ "$label" = mlx ]; then worker="$BASE_WORKER"; fi
    if [ "$label" = turbo ]; then engine=mlx; worker="$TURBO_WORKER"; fi
    "$cache/measure" "$lang/clips.json" "$engine" "$cache" "$worker" > "$lang/$label.jsonl"
    for repeat in 1 2 3; do
      "$cache/measure" "$lang/first.json" "$engine" "$cache" "$worker"
    done > "$lang/$label-start.jsonl"
  done
done
python3 "$root/Tests/Benchmark/score.py"
```
