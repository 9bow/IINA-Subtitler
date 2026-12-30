# IINA Subtitler

English | [한국어](README.ko.md) | [日本語](README.ja.md) | [简体中文](README.zh.md)

Open a local video in IINA to generate a translated UTF-8 SRT from its selected audio track. Apple Speech and Apple Translation are the default engines. The plugin identifies the spoken language locally, skips matching languages, and loads subtitles while it works.

IINA shows the detected language and subtitle count on completion. It also distinguishes existing subtitles, matching languages and silence. See the [playback comparison](docs/dialogue.md).

## Install

1. Use macOS 26 or later and an IINA release with plugins. Validation used IINA 1.5.2, macOS 26.5.1 and Apple Silicon. The helper includes arm64 and x86_64 code. Apple Speech availability depends on the device and source language.
2. Install FFmpeg if needed, for example with `brew install ffmpeg`. The helper checks `/opt/homebrew/bin/ffmpeg` and `/usr/local/bin/ffmpeg`. A custom path is available in preferences.
3. Download the `.iinaplgz` and its `.sha256` from the [latest release](https://github.com/9bow/IINA-Subtitler/releases/latest). The source archives omit the compiled helper and models. Verify the checksum in the download folder, then open the package with IINA or install it from **Settings > Plugins**. Enable IINA Subtitler.
4. In **Settings > Plugins**, click the information button beside **IINA Subtitler**, then **Settings**. Choose the interface and subtitle languages independently. Leave **Save SRT files in** blank for the movie folder. A full path or a path beginning with `~/` is also accepted.
5. Open a video. If the speech model is missing, choose **Download Apple Speech model and resume** in the Plugin menu. This explicitly requests Apple's download for the detected source language. To download a missing input model, enter the source code in **Spoken language** first. Install the required translation languages under System Settings > General > Language & Region > Translation Languages.

The helper is ad hoc signed and has no Developer ID notarization. For version 1.3.2, use `shasum -a 256 -c IINA-Subtitler-1.3.2-macos-universal.iinaplgz.sha256`. If macOS blocks a downloaded build, review the sources and build it locally. The local installer is `dist/IINA-Subtitler.iinaplgz`.

## Languages

- **Interface language** changes the settings page, Plugin menu, progress and built-in error messages. Choose English (default), 한국어, 日本語 or 简体中文. Reopen the Plugin menu to see updated titles. Switching the interface leaves subtitle jobs and saved progress alone. IINA controls its own window titles and plugin listing. System and external engine diagnostics can retain their original language.
- **Translate to** defaults to **System language**, the first preferred language in macOS. Choose English, Korean, Japanese, Chinese (Simplified) or Chinese (Traditional). **Other language** accepts a language code such as `fr` or `pt-BR` for other supported targets. Existing custom codes are preserved.
- **Audio** is detected automatically. The four languages support translation in both directions with the required models. Chinese speech is detected as `zh`. Both Chinese writing systems count as a match for Chinese audio, so the plugin skips it for either Chinese target. Translating a different language into Chinese uses separate files for the two scripts. See the [four-language checks](docs/validation.md#four-language-checks).

## Optional models

Choose **Language detection** and **Transcription** independently. Automatic detection prefers a verified local TinyLID model and otherwise uses Apple Speech. Transcription defaults to Apple Speech. See the [four-language comparison](docs/speech-comparison.md). Previous unsupported engine selections fall back to Apple. Leave **Spoken language** empty for detection. The [TinyASR model guide](docs/engines.md#tinyasr) explains how to download only what you need. **Show last error** displays the latest local diagnostic. See [1.2.0 tests](docs/recovery.md).

## Playback and recovery

- **Generate or resume subtitles** applies current preferences to the open video. Automatic processing can be disabled independently. **Show subtitle progress** displays the current status and **Stop and keep progress** stops background work.
- The helper streams the selected local audio input through FFmpeg, including a selected local external track. It uses mpv's FFmpeg stream index, with the audio ordinal as a fallback. The player can continue playing. Audio goes directly from the file to the helper, with no system audio capture or microphone access.
- Apple SoundAnalysis detects speech in 500 ms windows. Apple Speech compares transcription confidence across installed languages on up to six seconds of speech and discounts very short results. Only installed languages can win, so a missing model may cause a wrong guess. Set **Spoken language** to an input code to bypass detection. Region variants of the same language are treated as a match. No SRT is generated for a match or for silence.
- The detector retries quiet gaps of at least one second and windows with no detected speech, using up to 16 times the amplitude when there is enough headroom. This gain applies only to detection. Apple transcription reduces rumble with a 120 Hz high-pass filter. Playback audio is unchanged.
- For English, Japanese or Mandarin speech and Korean subtitles, the plugin prefers Apple Translation's low-latency strategy on macOS 26.4 or later when its language packs are installed. Other pairs and older systems keep the system strategy. See the [English comparison](docs/translation.md), [Japanese and Mandarin tests](docs/ja-zh.md) and [optional MLX worker](docs/engines.md#mlx-translation-on-apple-silicon).
- Brief pauses up to 300 ms can stay within one phrase when the combined duration is at most 7.2 seconds. Apple Speech can group neighbouring turns across gaps up to one second within an eight-second cue. The built-in recognizers get up to 350 ms of extra audio on either side of an utterance. This context does not extend the subtitle or its recorded time range. External speech workers receive only the detected speech interval.
- A work file such as `Movie.Subtitler-<id>.ko-wip-.srt` appears after the first translated cue. Each completed section is saved with its media time. After a seek, the plugin looks back up to eight seconds in unprocessed audio to find the start of the current phrase. It translates that phrase first and fills earlier gaps later. Closing the window, switching files, switching audio tracks or quitting IINA preserves completed work. An interrupted utterance may be retried.
- Reopening the same video with the same inputs and settings restores its cues and fills only unfinished intervals, including gaps before a seek. Saved cues keep their times and text. Speech detection can split the remaining audio differently when it restarts at a gap. Completion renames the work file to `Movie.Subtitler-<id>.ko.srt`. An existing final file is reused. Other subtitle files keep their original names and contents.
- IINA can auto-select a nearby SRT from a different audio track. During the first two seconds of automatic processing, the plugin checks the first unconfirmed selection against its generated filename pattern for the current video. It deselects that track until the helper confirms the matching output. You can still select the file manually.
- Each job ID includes the media and audio file identities, size and modification time, selected stream, target, output preference and selected engines. On a filesystem with stable file IDs, moving or renaming an in-progress movie within a volume lets it resume under its new name. The earlier partial file is left untouched in its original location. A copy, a different volume, a replaced input or different settings can start a new job.
- The plugin stores translated cues and processed ranges in its private IINA data directory until completion. Keep this checkpoint to resume. SRT files alone cannot distinguish an unprocessed gap from verified silence. A job lock prevents two windows from writing the same file. To regenerate a completed translation, move its generated SRT aside, then run **Generate or resume subtitles**.

## Privacy and limits

The built-in pipeline runs locally. The package links the TinyASR runtime statically and contains no model weights. Only a model download requested from settings contacts Hugging Face. Apple model installation may require internet access. The plugin requests file-system access to launch its helper, read local media and save files, plus permission to show status messages. It requests no IINA network permission. [External workers](docs/engines.md) are user-selected executable programs and can send their input elsewhere.

Local, finite-duration videos are supported. Streaming URLs, DRM and live sources are outside this implementation. The detected language applies to the track. Short introductions, background vocals, accents and multilingual dialogue can affect recognition. Subtitle timings follow the file's audio timeline. Player effects and manual audio delays are not applied. Very short utterances or sustained speech without pauses can cause imperfect boundaries. A cold model start can delay the first subtitle.

## Build and test

Use a macOS 26 SDK with Swift, command line developer tools, Node.js for tests and FFmpeg for media tests. Build with Swift 6.3 and the macOS 26.4 SDK or later for explicit translation strategy selection.

```sh
rustup toolchain install 1.96.0 --profile minimal --target aarch64-apple-darwin,x86_64-apple-darwin
./scripts/build.sh
./scripts/test.sh
./scripts/test.sh --native
```

The build fetches pinned TinyASR sources and compiles them offline using rustup and Cargo. It writes a universal package and checksum to `dist/`. The native suite rebuilds the package, synthesizes a temporary English test video with macOS `say`, and exercises both external test workers and installed Apple English speech and English/Korean translation assets. It requires a session with access to those services. The tests do not install system models or change IINA settings.

See the [engine comparison and validation notes](docs/validation.md), [worker protocol](docs/engines.md) and [third-party notices](plugin/THIRD-PARTY-NOTICES.txt).

## Releases

Work on `develop`. For a release, update `plugin/Info.json`, run the native tests, and promote the tested commit to `main`. Tag that commit with the matching `vX.Y.Z` version. A local release build runs with `IINA_RELEASE_TAG=v1.3.2 scripts/package-release.sh` for version 1.3.2 and writes the installer and checksum to `.build/release/`.

The manual [Build Release workflow](.github/workflows/release.yml) follows [OST's release workflow](https://github.com/9bow/OST/blob/main/.github/workflows/release.yml). By default it tests and packages on macOS and retains the artifacts for seven days. To create a new GitHub release, dispatch it against the pushed version tag with `gh workflow run release.yml --ref vX.Y.Z -f publish=true`. Only the publishing job has write access. It checks the checksum and requires an existing tag that matches the manifest. Pushing a branch or tag alone does not run the workflow.

## Related projects and design

The [IINA plugin list](https://iina.io/plugins/) and [plugin API](https://docs.iina.io/) informed this implementation. [Whisperina](https://github.com/yuxiqian/whisperina) offers Whisper through IINA's subtitle search. [Realtime Speech Translator](https://github.com/isparkyou-github/iina-realtime-speech-translator) provides translated overlays. [LocalSub](https://github.com/junghyukhan/iina-localsub) offers automatic local transcription and caching, and [Smart Caption](https://github.com/Ledyce-Lee/IINA-Smart-Caption) supports transcription and translation workflows. Their reviewed implementations did not establish the combined behavior of language-based skipping, selected-track translation and persistent recovery of disjoint intervals. [9bow/OST](https://github.com/9bow/OST) provided a reference for the Apple defaults and separate local engines.

IINA's [events](https://docs.iina.io/interfaces/IINA.API.Event.html), [mpv bridge](https://docs.iina.io/interfaces/IINA.API.MPV.html) and [external execution](https://docs.iina.io/interfaces/IINA.API.Utils.html) connect to a per-window Swift helper. The helper uses [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber), [TranslationSession](https://developer.apple.com/documentation/translation/translationsession), [SoundAnalysis](https://developer.apple.com/documentation/soundanalysis) and [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR).
