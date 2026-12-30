# IINA Subtitler

[English](README.md) | [한국어](README.ko.md) | [日本語](README.ja.md) | 简体中文

在 IINA 中打开本地视频后，插件会自动检测所选音轨的语言，将语音翻译为指定语言并生成 UTF-8 格式的 SRT 字幕。生成过程中即可查看已完成的字幕。默认引擎 Apple Speech 和 Apple Translation 都在 Mac 上运行。

IINA 在检测到语言时显示语言名称，生成完成后显示字幕条数。加载已有字幕和语言相同时有单独提示。详见[播放对比](docs/dialogue.md)。

## 安装与首次使用

1. 需要 macOS 26 或更高版本，以及支持插件的 IINA。安装包包含适用于 Apple Silicon 和 Intel 的代码。Apple Speech 的可用性取决于设备和语言。
2. 如果尚未安装 FFmpeg，可以运行 `brew install ffmpeg`。插件会查找 `/opt/homebrew/bin/ffmpeg` 和 `/usr/local/bin/ffmpeg`。如果安装在其他位置，请在设置中填写可执行文件的绝对路径。
3. 从[最新版本](https://github.com/9bow/IINA-Subtitler/releases/latest)下载 `.iinaplgz` 和 `.sha256` 到同一文件夹。对于 1.3.1 版，请在该文件夹运行 `shasum -a 256 -c IINA-Subtitler-1.3.1-macos-universal.iinaplgz.sha256` 进行校验。源代码压缩包不包含已编译的辅助程序和模型。
4. 在 IINA 的设置 > 插件中安装本地插件包，启用 **IINA Subtitler**。点击插件旁边的信息按钮，打开 **Settings**。
5. 在 **Interface language** 中选择 **简体中文**。如需为英语视频生成中文字幕，请在 **字幕语言** 中选择 **简体中文** 或 **繁体中文**，然后打开视频。将 **SRT 保存位置** 留空即可保存在视频所在文件夹。也可以输入绝对路径或使用 `~/Movies/Subtitles` 格式。

辅助程序仅使用临时签名，未经 Apple Developer ID 公证。如果 macOS 阻止运行，请检查源代码后在本机编译。

## 语言与引擎

- **界面语言** 决定设置、插件菜单、进度和错误提示的语言。默认为英语，也可选择韩语、日语或简体中文。重新打开菜单即可看到新语言。切换界面语言不会影响字幕任务和已保存的进度。IINA 自身界面、系统和外部引擎的诊断信息可能使用各自的语言。
- **字幕语言** 默认为 macOS 首选语言列表中的第一种语言。可直接选择英语、韩语、日语、简体中文或繁体中文。选择 **其他语言** 后可以输入 `fr`、`pt-BR` 等代码。插件会保留之前保存的自定义语言代码。
- **语音语言** 留空时，自动检测优先使用已安装且通过校验的 TinyLID，否则使用 Apple Speech。详见[四种语言的对比结果](docs/speech-comparison.md)。误判时或安装模型前请填写语言代码。如果语音和字幕语言相同，或全程没有语音，则不生成字幕。中文语音与简体中文、繁体中文均视为同一种语言。从其他语言翻译为中文时，简体和繁体字幕分别保存。
- **语音识别** 默认使用 Apple Speech。缺少模型时，请在插件菜单中选择 **下载 Apple Speech 模型并继续**。下载前请指定语音语言。
- **TinyASR** 可分别用于语言检测和语音识别。在可选模型中，仅检测语言时选择 TinyLID，语音识别时选择对应语言并下载。只从 Hugging Face 下载缺少的文件，已下载的共享文件会重复使用。可在设置中查看上次错误。
- **翻译** 默认使用 Apple Translation。请在系统设置 > 通用 > 语言与地区 > 翻译语言中下载源语言和目标语言。在 macOS 26.4 或更高版本上将英语、日语或普通话翻译为韩语时，优先使用已安装的低延迟语言包。Apple Silicon 用户还可以参考 [MLX 引擎设置](docs/engines.md)。

## 播放与恢复

- 关闭自动翻译或在播放时更改了设置后，请在插件菜单中选择 **生成或继续生成字幕**。选择 **查看字幕生成进度** 可确认当前状态，选择 **停止并保存进度** 可中断任务。
- 插件读取所选的内置音轨或本地外部音轨，并使用 Apple SoundAnalysis 检测语音片段。对于可能漏检的低音量片段，只在检测阶段提高音量并重新检查。播放和语音识别均使用原始音频。
- 保存第一条字幕后，会生成类似 `Movie.Subtitler-<id>.zh-wip-.srt` 的临时文件。跳转播放位置后，插件会在尚未处理的音频中向前回溯最多8秒，找到当前语句的起点。插件会优先翻译这句话，随后补齐跳过的片段。关闭窗口、切换文件或音轨、退出 IINA 都会保留已完成的结果。中断时正在处理的语句可能会重试。
- 使用相同设置重新打开同一视频时，插件会保留已保存字幕的时间和内容，仅处理剩余片段。完成后会从文件名中移除 `-wip-`。如果已经有完整的字幕文件，插件会直接使用它。要重新生成，请先移走该 SRT 文件再启动任务。
- 进度记录保存在 IINA 的插件数据文件夹中。单靠临时 SRT 无法区分未处理的片段和已确认的静音片段。在同一磁盘卷上移动或重命名文件时，如果文件标识符保持不变，仍可继续处理。复制或替换文件、更改音轨、字幕语言、保存位置或引擎可能会新建任务。

## 隐私与限制

内置引擎直接读取文件中的音频，不录制系统音频或麦克风。插件需要文件访问和屏幕消息显示权限。下载 Apple 模型时可能需要联网。外部语音识别程序会收到音频，外部翻译程序会收到文本。这些程序可能向其他服务发送数据，请只选择可信的程序。

支持时长确定的本地视频。暂不支持流媒体网址、DRM 和直播。每条音轨只检测一次语言，混合语言对话或较短的开场白可能导致误判。字幕时间以原始音频为准，播放器中设置的音频延迟和效果不会改变字幕时间。

## 构建与验证

需要 macOS 26 SDK、Swift、命令行开发工具、Node.js 和 FFmpeg。要启用低延迟翻译选项，请使用 Swift 6.3 和 macOS 26.4 SDK 或更高版本。

```sh
rustup toolchain install 1.96.0 --profile minimal --target aarch64-apple-darwin,x86_64-apple-darwin
./scripts/build.sh
./scripts/test.sh
./scripts/test.sh --native
```

安装文件为 `dist/IINA-Subtitler.iinaplgz`。集成测试需要英语语音识别模型以及英语、韩语翻译语言包。

[四种语言的验证结果](docs/validation.md#four-language-checks) | [翻译质量与速度](docs/translation.md) | [日语和普通话视频测试](docs/ja-zh.md) | [发布流程](README.md#releases) | [参考项目](README.md#related-projects-and-design) | [第三方声明](plugin/THIRD-PARTY-NOTICES.txt)
