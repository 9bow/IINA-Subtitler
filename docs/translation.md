# English-to-Korean translation on Apple Silicon

IINA Subtitler 1.0.2 keeps Apple Speech and uses Apple Translation with the [low-latency preference](https://developer.apple.com/documentation/translation/translationsession/strategy) for English to Korean. The two Apple configurations returned identical subtitles. The low-latency setting reduced time spent in translation by 30% with this Mac's installed language packs. HY-MT 1.5 7B is the alternative for users who value meaning preservation over startup and processing speed. See the [MLX worker setup](engines.md#mlx-translation-on-apple-silicon).

The plugin requests low latency only on macOS 26.4 or later with the required assets installed and a build compiled against the new SDK. Other language pairs, earlier systems and unavailable preferred assets retain the system strategy. Apple may fall back to a supported strategy. We measured the requested strategy and observed output. We cannot identify the exact underlying model used by the service.

Before the comparison we chose a practical rule for similar quality. Prefer the faster option within 1.0 chrF++ point of the best on the 240 paired recordings, provided omissions and obvious meaning errors do not increase. The two Apple settings tie on quality, including the exact errors. The MLX comparison depends on the metric. Apple leads on wording match against the FLEURS and WWDC references. HY-MT 7B leads Apple on FLEURS COMET and made fewer serious errors in the small review. These signals do not establish equivalent quality across engine families.

## Apple strategies

Three runs per strategy after warmup rotated the execution order. Each run translated the same 331 cues sequentially. First and total times are medians of three runs. Warm values pool 990 calls per strategy. All nine runs matched the baseline for every cue after the plugin's whitespace normalization.

| Apple Translation preference | First call (ms) | Warm median (ms) | Warm p95 (ms) | All 331 (s) |
|---|---:|---:|---:|---:|
| System default in 1.0.1 | 149.2 | 54.21 | 75.47 | 18.17 |
| Explicit high fidelity | 133.0 | 53.79 | 75.08 | 17.81 |
| Low latency in 1.0.2 | 120.5 | 36.47 | 56.38 | 12.70 |

The original default reported a high-fidelity preference. The two explicit strategies reported installed assets. The new setting also matched the default on the 84 WWDC cues, 18 NASA cues and 240 original English sentences.

Across five paired runs of the two complete packages on the 287-second address, median time to publish a final SRT fell from 13.59 to 12.38 seconds, about 9%. Version 1.0.2 finished sooner on four of the five pairs. Median time to the first work file was essentially unchanged at 0.67 and 0.68 seconds respectively. Speech processing, disk I/O and service warmup contribute to these times. A separate strategy-only comparison with the earlier voice detector gave 10.84 and 9.58 seconds over three runs each. Only the paired complete packages are used for the release comparison.

## Translation results

### Shared input

The quality scores cover all 240 spoken English prompts, including the missed prompt. The new half consists of 120 recordings separate from the earlier segmentation work. The warm median and p95 measure translation time per cue on the 331-input sequence. Apple used three rotated trials, each MLX model one full trial. An MLX process remains loaded across the requests.

| Engine | chrF++ | New 120 | COMET | Median (ms) | p95 (ms) | Failed | No Hangul |
|---|---:|---:|---:|---:|---:|---:|---:|
| Apple low latency | 32.91 | 32.12 | 0.8607 | 36.5 | 56.4 | 0 | 0 |
| Apple default (1.0.1) | 32.91 | 32.12 | 0.8607 | 54.2 | 75.5 | 0 | 0 |
| HY-MT 1.5 7B | 30.49 | 30.76 | 0.8895 | 2408.5 | 4273.1 | 0 | 0 |
| HY-MT 1.5 1.8B | 27.36 | 26.59 | 0.8744 | 501.2 | 817.9 | 0 | 0 |
| TranslateGemma 4B | 26.14 | 26.64 | 0.8604 | 769.3 | 1163.3 | 0 | 0 |
| Qwen3 4B Instruct | 24.13 | 23.42 | 0.8438 | 892.4 | 1515.4 | 0 | 0 |
| Qwen3 1.7B | 17.94 | 18.87 | 0.7718 | 405.5 | 1028.2 | 2 | 2 |
| Qwen3 0.6B | 11.30 | 11.22 | 0.5977 | 207.6 | 446.0 | 0 | 18 |

Failures count missing responses. The last column counts nonempty responses that contain no Hangul syllables. This can flag unchanged English, but names or numbers alone can also trigger the check. Blank segments stayed in the quality computation. A replay continues after an error to measure all engines on the same inputs. Live jobs stop at the failed interval and preserve earlier cues.

On FLEURS the paired 95% bootstrap interval for Apple minus HY-MT 7B is +0.94 to +3.91 chrF++ points and -0.0370 to -0.0209 COMET. The direction of both comparisons is unchanged when dropping the one common missing prompt. This is evidence of a difference in what the metrics reward. It does not show a universally superior translation system.

### Real English videos

Each cell shows chrF++ / COMET. The WWDC column uses published Korean captions. The address and NASA columns use the diagnostic references described below. Compare engines within a column.

| Engine | WWDC, 30 passages | Address, 41 passages | NASA, 9 passages |
|---|---:|---:|---:|
| Apple low latency | 35.29 / 0.8497 | 45.98 / 0.9256 | 23.16 / 0.7698 |
| Apple default (1.0.1) | 35.29 / 0.8497 | 45.98 / 0.9256 | 23.16 / 0.7698 |
| HY-MT 1.5 7B | 30.20 / 0.8636 | 51.13 / 0.9414 | 22.68 / 0.8451 |
| HY-MT 1.5 1.8B | 27.74 / 0.8538 | 40.35 / 0.9251 | 20.09 / 0.8361 |
| TranslateGemma 4B | 25.53 / 0.8356 | 37.60 / 0.9202 | 18.85 / 0.8139 |
| Qwen3 4B Instruct | 27.04 / 0.8388 | 30.96 / 0.9059 | 17.06 / 0.7684 |
| Qwen3 1.7B | 23.00 / 0.7975 | 22.06 / 0.8581 | 13.95 / 0.7413 |
| Qwen3 0.6B | 16.45 / 0.6724 | 15.18 / 0.7084 | 8.20 / 0.5456 |

Warm median translation time per real video cue is shown below. It excludes the first call to each process. The timing run on the address reused the corresponding first 53 inputs of the longer 331-cue sequence.

| Engine | WWDC (ms) | Address (ms) | NASA (ms) |
|---|---:|---:|---:|
| Apple low latency | 34.8 | 33.1 | 41.9 |
| Apple default (1.0.1) | 57.0 | 54.0 | 57.1 |
| HY-MT 1.5 7B | 2414.6 | 2590.8 | 3335.4 |
| HY-MT 1.5 1.8B | 426.8 | 458.1 | 574.0 |
| TranslateGemma 4B | 586.1 | 742.6 | 865.6 |
| Qwen3 4B Instruct | 576.7 | 716.5 | 937.0 |
| Qwen3 1.7B | 398.2 | 333.8 | 428.9 |
| Qwen3 0.6B | 141.0 | 216.2 | 252.3 |

### Control without speech recognition

The reference English sentences were translated as 240 complete requests. Changes from the video test include recognition errors, cue boundaries and the missed utterance. This comparison cannot isolate the impact of the recognizer alone.

| Engine | chrF++ | COMET | Median (ms) | p95 (ms) | Failed |
|---|---:|---:|---:|---:|---:|
| Apple low latency | 37.20 | 0.9049 | 53.3 | 84.9 | 0 |
| Apple default (1.0.1) | 37.20 | 0.9049 | 66.3 | 98.0 | 0 |
| HY-MT 1.5 7B | 32.91 | 0.9108 | 2225.3 | 3381.1 | 0 |
| HY-MT 1.5 1.8B | 29.85 | 0.9000 | 435.5 | 660.6 | 0 |
| TranslateGemma 4B | 28.74 | 0.8896 | 707.2 | 1066.9 | 0 |
| Qwen3 4B Instruct | 26.11 | 0.8774 | 821.5 | 1275.4 | 0 |
| Qwen3 1.7B | 19.48 | 0.8032 | 370.5 | 559.5 | 1 |
| Qwen3 0.6B | 11.94 | 0.6336 | 172.5 | 1101.9 | 0 |

### End-to-end time for the weekly address

This measures the standalone helper from startup until it reports the first work file and the final 53-cue SRT. Times are medians for repeated trials. The timing test starts with no subtitle files. No cached final subtitles were used.

| Engine | First work file (s) | Completed SRT (s) | Runs | Late starts | Late ends | Peak delay (s) |
|---|---:|---:|---:|---:|---:|---:|
| Apple low latency | 0.68 | 12.38 | 5 | 0 | 0 | 0.00 |
| Apple default (1.0.1) | 0.67 | 13.59 | 5 | 0 | 0 | 0.00 |
| HY-MT 1.5 7B | 5.42 | 102.65 | 3 | 0 | 0 | 0.00 |
| HY-MT 1.5 1.8B | 2.46 | 26.39 | 3 | 0 | 0 | 0.00 |
| TranslateGemma 4B | 3.28 | 40.42 | 1 | 0 | 0 | 0.00 |
| Qwen3 4B Instruct | 3.21 | 43.45 | 1 | 0 | 0 | 0.00 |
| Qwen3 1.7B | 2.28 | 24.16 | 1 | 0 | 0 | 0.00 |
| Qwen3 0.6B | 2.01 | 17.41 | 1 | 0 | 0 | 0.00 |

A simulated 1x playback clock starts with the helper. A late start means the work file first contained a cue after its intended start. A late end means it arrived after the cue would have disappeared. Peak delay is the maximum time past the intended start, with zero for early captions. Each column gives the median across runs. The first spoken cue begins at 5.53 seconds. This simulation excludes time to load the file in IINA and refresh its track.

The main Apple rows use the five release pairs. In the separate MLX measurement session we repeated 1.0.2 with Apple on the same address three more times. The median was 0.45 seconds to the first file and 8.67 seconds to the complete SRT. The two HY-MT models and Apple were run in different orders. The between-session variation is larger than the release improvement. The five paired runs are the appropriate comparison for the version change.

The initial MLX replay used a single prompt with no retry. Qwen3 0.6B hit the token limit on 67 of 331 cues, Qwen3 1.7B on 4 and TranslateGemma on 1. We tested the retry behavior on those failures, then repeated the affected full runs for the tables. A live Qwen3 0.6B trial had stopped at cue 19. The improved worker restored all 18 saved captions and finished all 53 with the original timings. Other inputs can still fail. The HY-MT models completed the first run without retries and use the same first-pass prompt and decoding settings.

### Review of meaning

The comparison included an exploratory review of every third prompt in the new half of FLEURS, starting at number 121. The reviewer saw the English source and recognized speech, with three Korean answers in shuffled order and engine labels hidden. We used seed 20261229. The reviewer had already seen aggregate results, some examples and error patterns. This is one AI-assisted review of 40 items, with possible stylistic bias. It cannot substitute for independent bilingual raters.

| Engine | Meaning retained | Partial error | Major error or omission |
|---|---:|---:|---:|
| Apple, both settings | 18 | 10 | 12 |
| HY-MT 1.5 1.8B | 16 | 14 | 10 |
| HY-MT 1.5 7B | 19 | 13 | 8 |

Partial errors include a lost qualifier or incorrect secondary detail. A wrong main fact, a reversed action, missing key information or an unusable sentence counts as a major error. Recognition errors count in these end-to-end judgments. HY-MT 7B received a better grade than Apple on 9 items, the same grade on 27 and a worse grade on 4. The smaller HY-MT model was faster and sometimes recovered the same recognition errors as the 7B model.

- At 00:44.690 in the weekly address, Apple rendered both "booms" and "busts" as an economic boom. HY-MT 7B preserved the distinction. Both retained the value of USD 300 billion at 01:14.520. TranslateGemma changed the amount by a factor of ten.
- In the NASA excerpt, the final English phrase about cherishing a memory was misrecognized. Apple translated the incorrect verb literally. HY-MT 7B came closer to the intended meaning. The 7B output also mangled the spaceflight term "rendezvous".
- On sample 145 an English recognition error changed fuel to a pool. Both HY-MT systems inferred fuel from the context. In sample 160 the 7B system used an incorrect landform for a sandbar. A generative model's correction can help or change facts.

## Installed package

IINA 1.5.2 displayed version 1.0.2 with automatic processing, target `ko`, Apple Speech, Apple Translation and an empty output folder. The installer SHA-256 was `d0c75ed8d9b48cbb72634c0ba9974f41cc14995718942f347b6cf86d77c2db44`. The package is ad hoc signed. The Apple and MLX comparisons used a separate benchmark runner and the native helper. These four runs used the installed plugin with its Apple engines.

We loaded new files in a dedicated running player and observed the selected track via [mpv JSON IPC](https://mpv.io/manual/stable/#json-ipc) at 40 ms intervals. The clock starts at the load request and ends when mpv reports the relevant selected track. Application startup and display refresh are excluded. The run order was the order in the table. Cache state and load affect these single measurements. We also sought to the given position and checked the player's current subtitle against the SRT.

| Video | Cues | First work track (s) | Final track (s) | Text checked at (s) |
|---|---:|---:|---:|---:|
| Weekly address | 53 | 2.40 | 14.50 | 47.795 |
| NASA interview | 18 | 0.94 | 5.62 | 66.650 |
| WWDC excerpt | 84 | 0.79 | 18.88 | 217.255 |
| FLEURS test, third batch | 70 | 0.76 | 19.59 | 341.055 |

The four SRTs matched their standalone 1.0.2 helper outputs byte for byte. The player selected audio stream index 2 on the address and 1 on the other files. Every generated cue contained Hangul.

### Normal-speed playback in IINA

In a second test, the installed plugin ran once per movie and engine on fresh local copies with no subtitles. Each engine used one dedicated player. The address ran first, then the NASA excerpt. The tests used 1x playback, a null audio device and the selected English track. The script resumed playback just after the file loaded. The harness checked the selected track until completion and sampled mpv subtitle text through the last cue. Median poll spacing was about 45 ms. The program checked the final SRT against the corresponding helper output byte for byte.

First track and final track times start at the file load request. The first cue delay is measured on the playback timeline, from the intended start of the first subtitle to the first matching player text within its interval. The address starts speaking at 5.53 seconds. The NASA excerpt starts at 0.12 seconds. Observed means that the player reported the expected text at least once during the intended interval. The test stops about 150 ms before the last cue ends. Late counts visible cues first observed over 150 ms after their start. These single trials measure the player state and exclude display hardware latency.

| Video | Translation | First track (s) | Final track (s) | First cue delay (s) | Observed | Late |
|---|---|---:|---:|---:|---:|---:|
| Weekly address | Apple low latency | 1.24 | 9.73 | 0.04 | 53/53 | 0 |
| Weekly address | HY-MT 7B | 9.42 | 169.99 | 3.87 | 53/53 | 3 |
| NASA Q&A | Apple low latency | 0.92 | 4.72 | 0.78 | 18/18 | 1 |
| NASA Q&A | HY-MT 7B | 6.80 | 65.33 | Missed | 17/18 | 2 |

The MLX trial selected the optional local HY-MT 1.5 7B worker. Apple Speech, target language and output folder stayed unchanged. The first three address cues appeared 3.87, 2.74 and 0.87 seconds late with HY-MT. All subsequent address cues appeared within 150 ms of their intended start. The first NASA cue ended at 6.66 seconds. The HY-MT work track was selected at 6.80 seconds after requesting the file, with playback started about 0.05 seconds after the request. The first matching line observed was the second cue at 8.50 seconds. The second and third cues were 1.79 and 1.63 seconds late. Both final NASA files contained all 18 captions. These measurements show why startup delay matters when dialogue starts immediately.

### Rechecking the restored Apple settings

We cleared the optional worker field and restored Apple Translation in IINA. On the first attempt with a new player, no subtitle file appeared within 60 seconds. Audio track 1 was selected. A separate check reported both Apple strategies ready. The cause of the timeout was not established. Reopening the same file with two seconds for the player to initialize and opening two fresh copies without the extra delay produced the original Apple SRT in 5.29, 5.10 and 5.23 seconds. Each run also displayed the expected text at 76.09 seconds.

A further test opened eight fresh copies sequentially in IINA. We switched away from four of them after three captions, then reopened each interrupted file. All four uninterrupted runs produced the original 18-cue file. An initial test expected the same cue count after interruption and stopped at the first 19-cue file. We checked that file and finished the three remaining jobs. Every resumed file preserved the exact three saved cues and their times. All four resumed files matched each other byte for byte and contained 19 Korean cues. There were no duplicate or overlapping time ranges and no work files remained.

The detector starts again at the next unfinished interval. Different windows can change the boundaries and wording of the remaining cues. Near 84 seconds, one phrase split into two. Each of the original 18 cue intervals was covered for at least 96.65% of its duration by the resumed subtitles. The overlap measures timing only. As a separate diagnostic, we used the midpoints between the original nine passage groups as cutoffs and assigned each cue by its midpoint. The original and resumed chrF++ scores against the same nine references were 23.16 and 24.21. This is too small a sample to infer an improvement. If automatic startup stalls, select **Generate or resume subtitles** from the Plugin menu to retry.

### Upgrading a work in progress

An initial 1.0.1 helper launch reported unavailable English and Korean translation assets. An immediate status check found both strategies installed and ready. No language pack or system setting changed. In three separate jobs 1.0.1 wrote 13, 28 and 46 captions before closing. The 1.0.2 helper restored all earlier times and translations and removed the work files after completion. The tests requested closure at 13, 28 and 45 cues. The last run saved one more before shutdown. All three completed SRTs were byte-identical to the uninterrupted 53-cue run. A further open preserved both hash and modification time.

### Seek, quit and reopen

A 1,344.6-second MKV repeated the same WWDC clip three times for the timeline test. A separate IINA instance loaded it on each attempt.

- Seeking forward to 16:41 produced a work cue at 16:43.53 in 0.40 seconds. The first quit preserved 10 cues. On reopening, the player selected the work track in 0.65 seconds and added speech at 00:37.64.
- Seeking back to 09:11 produced a work cue at 09:15.35 in 0.40 seconds. A final write landed just after the test socket disconnected. Once shutdown finished, the work file contained 21 cues, including all of the original 10.
- On the next open, IINA selected the partial track in 0.67 seconds and the helper filled the gap starting at 01:14.59. After 48.31 seconds the player selected the complete SRT. All 21 saved time ranges and translations remained unchanged among the 253 Korean cues. No duplicate ranges, overlaps or work files remained. The selected text at 16:44.975 and 09:16.78 matched the earlier work cues.
- All 387 English caption intervals intersected a Korean cue. The median time overlap was 94.74%. This is a timing measurement. A further open selected the complete file in 0.58 seconds with the same SHA-256 digest and modification time.

### Quiet speech

One original audio interval in FLEURS test batch 3 was too quiet for the usual detection pass. Starting in 1.0.2 the detector retries a nonzero window that had no detected speech when its peak is below 0.25 full scale. Only the retry uses four times the original amplitude. Playback and transcription receive the original signal.

The new extraction kept all 331 original timings, English transcripts and Korean translations and added one cue at 10:49.480-10:52.650 in batch 3. The number of prompts covered rose from 239 to 240. Across the same 240 original English recordings the complete pipeline changed from 8.93% to 8.66% WER, 4.64% to 4.41% CER and 32.91 to 32.99 chrF++. These figures include the previously missed sentence. We used the original frozen inputs for the engine comparison.

On 240 isolated speech samples, both versions detected all at the original volume and at a peak of -40 dBFS. At a peak of -50 dBFS detection improved from 237 to 240. Neither version detected speech on the 24 [ESC-50](https://github.com/karolpiczak/ESC-50) environmental sounds or four synthetic controls (silence, noise, hum and clicks) at any of the three levels. This is a small negative test. A quiet sound can still trigger a false positive. The added integration case combines normal speech, very quiet speech and silence and expects exactly two cues.

## Method

We used an Apple M5 with 32 GB of unified memory, macOS 26.5.1, the macOS 26.5 SDK, Swift 6.3.3 and local English and Korean assets. No evaluation audio or captions went to a hosted inference API.

- [Weekly address, September 26, 2009](https://commons.wikimedia.org/wiki/File:2009-09-26_President_Obama%27s_Weekly_Address.ogv) is a 287.104-second White House video. The helper read the original audio at stream index 2. For a separate diagnostic, the 53 generated cues were grouped into 41 passages. The reviewer prepared one Korean reference per passage from the speech and its [English transcript](https://commons.wikimedia.org/wiki/TimedText:2009-09-26_President_Obama%27s_Weekly_Address.ogv.en.srt) before inspecting the new model outputs. A previous review had already identified errors in the Apple subtitles. These references are reviewer-authored and carry an individual style preference.
- [NASA's live astronaut Q&A](https://commons.wikimedia.org/wiki/File:Live_Q%26A_with_NASA_Astronauts_in_Space.webm) provides a conversational check with a reporter and crew. The excerpt runs from 01:28.8 through 03:36.0 in the original recording. Its English audio was downmixed to mono 16 kHz PCM. Eleven review sentences were prepared before seeing candidate translations and joined into nine passages to match 18 English cues. These review references have the same limitations as those for the address.
- [Meet the Translation API](https://developer.apple.com/videos/play/wwdc2024/10117/?time=244) has [published Korean subtitles](https://developer.apple.com/kr/videos/play/wwdc2024/10117/?time=244). The speech-only excerpt covers 04:04.400-11:32.600. Its 129 English and Korean subtitle pairs share exact timestamps. We extracted 84 Apple Speech cues from the audio. For comparison we snapped each 15-second boundary to the closest midpoint between adjacent speech cues and assigned each reference by its midpoint. This produced 30 passages. The same groups were used across engines. These published captions are independent of this evaluation. Apple published both the reference subtitles and one of the translation systems, so terminology may favor that system. No WWDC content is distributed in the project.
- The primary test uses [FLEURS](https://huggingface.co/datasets/google/fleurs) by the [FLEURS authors](https://arxiv.org/abs/2205.12446), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), revision `70bb2e84b976b7e960aa89f1c648e09c59f894dd`. The first 180 eligible test IDs and the first 60 eligible development IDs give 240 distinct spoken English sentences with independent Korean references. Audio totals 1,803.96 seconds. Four 12-minute test videos each carry 60 recordings over a generated test pattern, one per 12-second slot. The first 120 test items had been used for the earlier speech segmentation experiments. The next 120 were new for this comparison.
- To hold transcription constant, a local echo worker returned Apple Speech's English text unchanged. Each translation engine then received the same 331 cues from version 1.0.1 in order, 53 from the address and 278 from FLEURS. The English text of each cue is the entire input. Captions were joined by the midpoint of each cue within its 12-second slot. One quiet FLEURS prompt, number 175, had no English cue. It stayed in the denominator with empty output for every engine. A failed translation also contributes empty text for the failed part. A live helper preserves its checkpoint and stops on an unrecovered error.
- [SacreBLEU](https://github.com/mjpost/sacrebleu) 2.5.1 computes corpus chrF++ with character order 6, word order 2, beta 2 and one reference. Larger values indicate closer wording. Inflection, loanwords, paraphrasing and word order affect this metric. Paired bootstrap intervals use the same 10,000 resamples of the 240 prompts for both systems, seed 20261229. The intervals describe variation across these prompts and do not account for choice of speaker, model or reference.
- [WMT22-COMET-DA](https://huggingface.co/Unbabel/wmt22-comet-da) provides a source-aware check. It uses each original English sentence, the generated Korean translation and its Korean reference. Larger values indicate better predicted quality. The real-video checks use the official English source for WWDC and the frozen English transcript for the two reviewer-authored references. The scores are model estimates. Neither metric is a percentage of correct translations.
- Manual checks include opposite economic conditions, large dollar amounts, dates, names, negation and pronouns. The sample does not establish performance on music, noisy films, overlapping speakers or other language pairs.

### Timing

Each engine processes one cue at a time. The Swift runner uses the plugin's `Engines.translate` implementation and a monotonic clock. Measurements include IPC with a persistent Python worker for the MLX engines. Warm statistics omit the first call in each process. They exclude speech recognition, model download and display rendering. Repeated processes may benefit from filesystem and system-service caches.

The separate video test starts a fresh packaged helper with an empty output directory and Apple Speech. It polls the same status file as IINA at 10 ms intervals. The first time ends when the first nonempty work file is reported. The final time includes decoding, voice detection, language identification, transcription, translation, checkpoints and SRT publication. IINA-specific measurements are listed separately.

### Model snapshots

All six MLX checkpoints use 4-bit weights. Each link pins the version used for local inference. The two smaller Qwen3 revisions match [OST's translation catalog](https://github.com/9bow/OST/blob/main/Sources/OSTCore/Resources/ModelCatalog.json). This test uses MLX LM in Python through the plugin's worker protocol.

| Family | Snapshots |
|---|---|
| HY-MT 1.5 | [1.8B](https://huggingface.co/mlx-community/HY-MT1.5-1.8B-4bit/tree/f6911967a04cfbeb2246a164fe1af5da2cc093ad), [7B](https://huggingface.co/mlx-community/HY-MT1.5-7B-4bit/tree/806395bf6a0be05660f5b44519152582c7336715) |
| TranslateGemma | [4B](https://huggingface.co/mlx-community/translategemma-4b-it-4bit/tree/5788ec08c047f3f2e17808101b8d9566ac930d58) |
| Qwen3 | [0.6B](https://huggingface.co/mlx-community/Qwen3-0.6B-4bit/tree/73e3e38d981303bc594367cd910ea6eb48349da8), [1.7B](https://huggingface.co/mlx-community/Qwen3-1.7B-4bit/tree/3b1b1768f8f8cf8351c712464f906e86c2b8269e), [4B Instruct 2507](https://huggingface.co/mlx-community/Qwen3-4B-Instruct-2507-4bit/tree/50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b) |

The Python 3.12.12 runtime used MLX 0.33.0, MLX LM 0.32.2 and Transformers 5.27.1. We verified the weight files against their published SHA-256 checksums. The worker disables Hub access at inference time. Each request uses greedy decoding with a 256-token limit. Qwen3 uses a separate system instruction and a repetition penalty of 1.05. An incomplete output gets one retry with a 1.12 penalty. The retry and Qwen settings were introduced after observing repetition in trial runs. The worker never commits text cut off by the token limit. HY-MT uses the [publisher's translation prompt](https://huggingface.co/tencent/HY-MT1.5-1.8B). TranslateGemma uses its [structured text prompt](https://huggingface.co/google/translategemma-4b-it) with explicit source and target codes.

### Downloadable results

The [1.0.2 release](https://github.com/9bow/IINA-Subtitler/releases/tag/v1.0.2) includes a separate translation report archive. Open the HTML file locally for the interactive Korean report. Its companion CSV has one row per engine and dataset. The paired FLEURS CSV contains the reference texts, frozen recognition, model outputs and COMET scores for all 240 prompts. The optional review fields use 0 for retained meaning, 1 for partial errors and 2 for major errors or omissions. Blank grades indicate unreviewed items. The JSON contains per-request latencies, model revisions and checksums, bootstrap intervals and measured playback results.

## Reproduce the measurement

Prepare English and Korean Apple language packs, FFmpeg with libx264, Python 3.12, and the [MLX launchers](engines.md#mlx-translation-on-apple-silicon) you wish to compare. Run the following from a built checkout. For the original frozen 331 cues, unzip the 1.0.1 release and set `helper` to that package's `bin/subtitler` before the freeze step. Version 1.0.2 rechecks very quiet windows and may find additional speech.

```sh
set -e
root="$PWD"
cache="$root/.build/cache"
framework="$cache/build-apple/whisper.xcframework/macos-arm64_x86_64"
helper="$root/.build/IINA-Subtitler.iinaplugin/bin/subtitler"
work=$(mktemp -d /private/tmp/iina-translation.XXXXXXXX)
bench="$root/Tests/Benchmark"
swiftc -O -whole-module-optimization -module-cache-path "$cache/modules" \
  -F "$framework" -framework whisper -Xlinker -rpath -Xlinker "$framework" \
  Sources/Engines.swift Sources/AppleSpeech.swift Sources/Audio.swift Sources/Progress.swift \
  "$bench/Translate.swift" -o "$work/replay"
cd "$work"
python3.12 -m venv --copies eval
eval/bin/python -m pip install sacrebleu==2.5.1
mkdir test dev
(cd test && ../eval/bin/python "$bench/fleurs.py" --translation 3)
(cd dev && ../eval/bin/python "$bench/fleurs.py" --split dev --translation 1)
curl -fL 'https://upload.wikimedia.org/wikipedia/commons/d/d5/2009-09-26_President_Obama%27s_Weekly_Address.ogv' -o Address.ogv
echo '61a6cd84f55e5b370424ba22068cda9105443d9de06a107d4151466130ff4923  Address.ogv' | shasum -a 256 -c -
eval/bin/python "$bench/compare_translation.py" freeze "$helper"
eval/bin/python "$bench/compare_translation.py" replay "$work/replay" apple apple.jsonl
eval/bin/python "$bench/compare_translation.py" time "$helper" apple
```

Repeat the last two commands with the absolute path to a model launcher in place of `apple` and a unique output filename. The script refuses to replace existing frozen inputs or result files. To benchmark the previous Apple default, export `Sources/Engines.swift` from `v1.0.1` with `git show` and substitute that file in the compilation command. Speech selection is handled by the helper in the freeze step. To test translation on the written English reference instead of recognized speech, run the following in the same work directory.

```sh
eval/bin/python "$bench/compare_translation.py" clean "$work/replay" apple apple-clean.jsonl
```

For the optional COMET check use a separate environment with `unbabel-comet==2.2.7`, `torch==2.16.0`, `transformers==4.57.6`, `numpy==1.26.4` and `setuptools==80.10.2`. Use the unmodified [COMET snapshot](https://huggingface.co/Unbabel/wmt22-comet-da/tree/2760a223ac957f30acfb18c8aa649b01cf1d75f2) with `hparams.yaml` and `checkpoints/model.ckpt` in `wmt22-comet-da/`. Place the [encoder configuration and tokenizer](https://huggingface.co/FacebookAI/xlm-roberta-large/tree/c23d21b0620b635a76227c604d44e43a9f0ee389) in the sibling directory `xlm-roberta-large/`. The command runs locally on the CPU. Replace `replay` with `clean` and use the second result file to score the control. The CPU predictor reproduced the GPU mean on all 240 Apple outputs to within 0.000001.

```sh
judge/bin/python "$bench/compare_translation.py" comet replay \
  "$work/wmt22-comet-da/checkpoints/model.ckpt" apple.jsonl
```
