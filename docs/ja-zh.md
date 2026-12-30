# Japanese and Mandarin video tests for Korean subtitles

Version 1.1.1 keeps Apple Speech and Apple Translation as defaults. On macOS 26.4 and later, the plugin now prefers the installed low-latency translation model for Japanese and Mandarin to Korean, as it already did for English. Other pairs, older systems and installations without that model keep Apple's system strategy.

## Test material

Four excerpts from Wikimedia Commons provided six test conditions. Times are seconds in the source. The links identify the videos and the revisions of the source-language captions used for scoring.

| ID | Video | Interval | TimedText cues |
| --- | --- | --- | --- |
| J1 | [Digital Agency News, introduction by a digital agency official](https://commons.wikimedia.org/?curid=153435937) | 41.574-69.502 | [9-14](https://commons.wikimedia.org/w/index.php?oldid=1143975878) |
| J2 | [WebTV Aso workplace interview](https://commons.wikimedia.org/?curid=122294413) | 17.190-66.000 | [4-17](https://commons.wikimedia.org/w/index.php?oldid=1144084964) |
| C1 | [China News Service BNO briefing](https://commons.wikimedia.org/?curid=101213728) | 0-49.000 | [1-10](https://commons.wikimedia.org/w/index.php?oldid=686143185) |
| C2 | [Geekerwan vivo and MediaTek discussion](https://commons.wikimedia.org/?curid=157537065) | 15.482-48.064 | [6-18](https://commons.wikimedia.org/w/index.php?oldid=979826861) |

J3 and C3 repeat J2 and C2 with a controlled music mix. The [1904 Sousa Band recording](https://commons.wikimedia.org/wiki/File:Victor-31354-c2056.ogg) starts at 60 seconds, with signal standard deviation 8 dB below the original soundtrack. Each clip uses mono 16 kHz audio normalized to 0.94 peak and muxed as PCM with 640-pixel-wide video in MKV without language tags. These pairs test added music on the same dialogue. They cannot establish performance on film soundtracks, overlapping speakers in general or Cantonese.

## Speech recognition

The helper used the same speech detection and automatic language identification with a pass-through translation worker. Character error rate (CER) is edit distance divided by reference length after NFKC, case folding, OpenCC traditional-to-simplified conversion for Mandarin and retention of letters, marks and numbers. Lower is better. Edited captions, fillers, numeric spelling and names can contribute to errors.

| Clip | Characters | Apple Speech CER | MLX Whisper Large v3 Turbo 4-bit CER |
| --- | ---: | ---: | ---: |
| J1 | 177 | 11.86% | 3.39% |
| J2 | 300 | 12.67% | 12.33% |
| J3 | 300 | 14.33% | 14.67% |
| C1 | 138 | 4.35% | 6.52% |
| C2 | 173 | 16.76% | 29.48% |
| C3 | 173 | 16.76% | 15.61% |

MLX had a clear advantage on J1. Both recognizers were close on the Japanese interview. MLX omitted part of a speaker's job description in C2. Segmentation changed in C3, so the smaller error there does not show that music improves recognition.

## Translation on identical text

The [benchmark](../Tests/Benchmark/Translate.swift) accepts an engine and an optional source code (default en). Replay one line per request with ja or zh. Join selected cues in source order, starting a new line after these one-based positions within each excerpt.

- J1 ends at 2, 3, 4 and 6. J2 uses all 14 lines individually.
- C1 ends at 3, 6, 7, 8, 9 and 10. C2 ends at 1, 3, 4, 6, 7, 9, 11 and 13.

Scores use sacreBLEU 2.6.0 chrF++ with word order 2 against one AI-written Korean reference per group prepared before reviewing translations. Higher means greater text overlap. These scores are sensitive to phrasing and do not measure semantic accuracy as a percentage. There was no independent bilingual panel.

| Source | Engine | chrF++ | First request ms | Warm median ms |
| --- | --- | ---: | ---: | ---: |
| Japanese (18) | Apple system | 33.84 | 184.12 | 63.54 |
| Japanese | Apple low latency | 33.84 | 180.51 | 30.28 |
| Japanese | MLX HY-MT 1.5 7B 4-bit | 36.08 | 9914.03 | 2217.38 |
| Mandarin (14) | Apple system | 34.72 | 151.43 | 55.47 |
| Mandarin | Apple low latency | 34.72 | 127.25 | 35.83 |
| Mandarin | MLX HY-MT 1.5 7B 4-bit | 30.93 | 9990.87 | 2473.43 |

Apple ran three times per strategy in system, fast, fast, system, system, fast order for each language. The first column of timings takes the median of first requests, and the warm median pools all remaining calls. MLX ran once per language with worker startup included in its first request. All 32 groups produced identical text across Apple runs. Warm median latency fell by 52% for Japanese and 35% for Mandarin. MLX scored higher on Japanese source text, but this small sample cannot establish a general quality advantage.

## Video to Korean SRT

On an Apple M5 with macOS 26.5.1, each video started a fresh packaged helper and output directory. Apple combines Speech and Translation. MLX combines the [external workers](engines.md) with Whisper Large v3 Turbo Q4 (660c343bbf4e52ac257f0b7d952e5388e6f93bef) and HY-MT 1.5 7B 4-bit (806395bf6a0be05660f5b44519152582c7336715). No worker weights are distributed.

Times are seconds from helper launch to first SRT on disk and to process exit, polling about every 25 ms. They include decoding, detection, recognition and translation. Each score compares the complete Korean text joined with spaces to that clip's grouped references joined with spaces. Cue boundaries differ from the text-only test.

| Clip | Apple chrF++ | MLX chrF++ | Apple first / total | MLX first / total |
| --- | ---: | ---: | ---: | ---: |
| J1 | 30.11 | 31.57 | 0.75 / 1.55 | 13.18 / 26.57 |
| J2 | 41.41 | 34.87 | 0.55 / 2.27 | 15.93 / 79.01 |
| J3 | 37.40 | 37.72 | 0.66 / 2.56 | 16.34 / 42.36 |
| C1 | 31.80 | 36.50 | 0.75 / 2.61 | 8.92 / 29.71 |
| C2 | 31.52 | 30.50 | 0.70 / 1.36 | 19.66 / 29.12 |
| C3 | 28.81 | 34.02 | 0.95 / 1.69 | 15.04 / 32.23 |
| Median | | | 0.72 / 1.98 | 15.49 / 30.97 |

These are successful sequential runs with previously loaded system services. A second Apple pass took 0.66 / 1.84 seconds at the median. An earlier Apple J1 run took 11.22 seconds to first output. First launch can miss opening lines. Both pipelines made mistakes. Apple changed Nathan to Masson in C2. MLX introduced Nokia in place of Dimensity in C3 despite its higher overlap score. Neither reliably preserved the game of catch in J2.

## Installed plugin

IINA 1.5.2 used Korean for the interface and subtitles, automatic processing, Apple engines and the video folder. Each file was opened paused with audio output disabled. The table measures file load to first selected subtitle track and to final selected SRT. At each cue midpoint, an exact seek verified the active subtitle text ignoring whitespace. All six final files matched the 1.1.0 baseline byte for byte.

| Clip | First selected s | Final selected s | Cues verified |
| --- | ---: | ---: | ---: |
| J1 | 2.518 | 3.031 | 3 |
| J2 | 0.839 | 2.143 | 13 |
| J3 | 0.808 | 1.946 | 11 |
| C1 | 1.007 | 2.409 | 14 |
| C2 | 0.788 | 1.400 | 3 |
| C3 | 0.802 | 1.462 | 4 |

The native integration suite passed 14/14 in isolation, including seek and restart recovery. A separate run during MLX benchmarking had three failures involving language availability and timeout. A Japanese helper run also reported missing packs before succeeding twice without settings changes. The cause remains unresolved. Failed attempts are excluded from timings. The installed-player check covers the Apple defaults. MLX timings come from the helper.
