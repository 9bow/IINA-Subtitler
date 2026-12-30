# 1.2.0 startup, language detection and model verification

Tests used an Apple M5 Mac, macOS 26.5.1 and IINA 1.5.2. The final universal installer is 1,499,751 bytes. Its SHA-256 is `67e49af1431cb50d01c7d5fd997cec8daf0a01be97f6c80fbc3d3dda19bd3663`.

## Transient Apple Translation availability

A standalone Swift probe repeated the previous language availability and translation calls for Japanese, English and Mandarin to Korean. In the first Japanese process the low-latency query returned installed and translation failed. After a 250 ms wait both the low-latency and system queries returned supported. A direct translation also failed. After another 500 ms the low-latency query returned installed and the same input succeeded. Elapsed time including calls was 1.53 seconds. No settings or downloads changed. The other 11 serial and 45 concurrent probes succeeded on the first try. This does not establish a macOS service failure mechanism or a link to MLX load.

The old helper mapped a single supported result directly to a missing-pack failure. It also stopped on a translation-time notInstalled error. The [availability API](https://developer.apple.com/documentation/translation/languageavailability/status) describes readiness at query time. The original probe's numeric NSError code alone could not distinguish the Swift error cases.

1.2.0 discards the failed session and retries the same text after 250, 500 and 1000 ms for notInstalled or internalError. It checks availability again, adds no sleep on success and leaves genuinely unsupported pairs alone. A persistent missing pack still surfaces the install instructions. The retry test injects mixed errors, persistent absence, unsupported pairing and cancellation. No user model was removed.

## Unexpected exits

- In an isolated directory, the old 1.1.1 helper without its required library failed in dyld with SIGABRT before it could write a job status. Six baseline IINA runs with a working installation succeeded. This reproduces a possible cause of the generic exit warning. A blocked library and a missing library can produce different OS messages.
- Launching IINA during screen lock also produced a host display-link error (-6661) before video processing. The host worked after unlock. A plugin cannot repair display creation in IINA or diagnose a host that never loads it.
- The final package contains a single executable under bin, with the TinyASR runtime statically linked. No model weights, private dynamic libraries or test recordings are in the archive. Both architectures passed signature and architecture checks. Only arm64 was executed. The helper is ad hoc signed and has no Developer ID notarization.
- **Show last error** displays one local diagnostic with time, engine choices, last observed processing stage, error category and a template if available. Before the first status, the stage is startup. A loader failure, runtime trap, stale heartbeat (75) and other exits are distinguishable when IINA supplies the corresponding evidence. Paths, subtitle text, audio and raw stderr are excluded. The stage may lag a fast failure between polls.

## Installed player

The test used fresh copies of 10-second untagged MKVs with macOS synthesized speech, a null audio output and Apple Translation. For each run the test waited for a selected final Korean SRT, confirmed Hangul and sought to two seconds to check the active subtitle against the file. Elapsed time includes the final seek and polling. These short synthetic examples check functionality, not transcription accuracy.

| Detection | Transcription | Source languages | Passed | Median seconds |
| --- | --- | --- | ---: | ---: |
| Apple | Apple | Japanese, English, Mandarin | 12/12 | 1.29 |
| TinyLID | Apple | Japanese, English, Mandarin | 6/6 | 0.91 |
| TinyLID | TinyASR | Japanese | 5/5 | 0.84 |
| Apple | TinyASR | Japanese | 4/4 | 1.36 |

The settings download initially stalled in a development build. IINA 1.5.2 reads [globalEntry](https://github.com/iina/iina/blob/v1.5.2/iina/JavascriptPlugin.swift#L381) for the shared request handler. The corrected installer processed the pending TinyLID request and the Japanese download reached Ready. The player retained the models after switching the engines back to Apple. The interface and subtitle target were Korean.

A separate helper test ran each detection and recognition combination on Japanese, Mandarin and English to Korean and Korean to English. All 16 jobs produced a translated cue. The four language packages share two files. Repeating all five install requests left the six files and their verification records unchanged, including inode and modification time. A missing Mandarin model produced a download instruction before installation. The installed player test only downloaded TinyLID and Japanese.

The JavaScript suite passed 20 tests. Swift tests covered retry behavior and progress. All 14 packaged integration tests passed, including quiet speech, delayed audio, a seek inside speech, exit and resume, external engines and protection of existing subtitle files.
