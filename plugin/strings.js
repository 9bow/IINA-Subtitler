"use strict";

// English is the source and fallback. Keep columns in Korean, Japanese, Simplified Chinese order.
const languages = ["ko", "ja", "zh-Hans"];
const phrases = {
  "Automatic (prefer installed TinyLID)": ["자동 (설치된 TinyLID 우선)", "自動 (導入済みのTinyLIDを優先)", "自动 (优先使用已安装的 TinyLID)"],
  "Language detection": ["언어 감지", "言語判定", "语言检测"],
  "Optional models": ["선택 모델", "追加モデル", "可选模型"],
  "Download": ["다운로드", "ダウンロード", "下载"],
  "Downloading": ["다운로드 중", "ダウンロード中", "正在下载"],
  "Ready": ["사용 가능", "使用可能", "可用"],
  "Download failed": ["다운로드 실패", "ダウンロード失敗", "下载失败"],
  "Show last error": ["마지막 오류 보기", "直近のエラーを表示", "显示上次错误"],
  "No error recorded.": ["기록된 오류가 없습니다.", "エラーの記録はありません。", "没有错误记录。"],
  "Downloads from TelegramMessenger/TinyASR on Hugging Face. Speech models include shared files on first download. No media is uploaded.": [
    "Hugging Face의 TelegramMessenger/TinyASR에서 받습니다. 받아쓰기 모델의 공용 파일은 처음에만 받습니다. 영상과 음성은 전송하지 않습니다.",
    "Hugging FaceのTelegramMessenger/TinyASRから取得します。共通ファイルは初回のみ取得します。動画や音声は送信しません。",
    "从 Hugging Face 的 TelegramMessenger/TinyASR 下载。首次下载语音模型时包含共享文件。不会上传视频或音频。"
  ],
  "Download {0} in Subtitler preferences.": ["Subtitler 설정에서 {0} 모델을 다운로드하세요.", "Subtitler設定で{0}をダウンロードしてください。", "请在 Subtitler 设置中下载 {0}。"],
  "TinyASR does not support {0} in this plugin.": ["이 플러그인은 TinyASR의 {0} 언어를 지원하지 않습니다.", "このプラグインではTinyASRの{0}に対応していません。", "此插件的 TinyASR 不支持 {0}。"],
  "Subtitler preferences": ["Subtitler 설정", "Subtitlerの設定", "Subtitler 设置"],
  "Interface language": ["화면 언어", "表示言語", "界面语言"],
  "Translate automatically when a video opens": [
    "영상을 열 때 자동으로 번역", "動画を開いたときに自動で翻訳", "打开视频时自动翻译"
  ],
  "Uses the selected audio track. Matching languages and silent sections are skipped.": [
    "선택한 오디오 트랙을 사용합니다. 음성과 자막 언어가 같거나 음성이 없는 구간은 건너뜁니다.",
    "選択中の音声トラックを使用します。音声と字幕の言語が同じ場合や、発話のない区間は翻訳しません。",
    "使用所选音轨。语音和字幕语言相同时不翻译，并跳过没有语音的片段。"
  ],
  "Subtitles": ["자막", "字幕", "字幕"],
  "Translate to": ["자막 언어", "字幕の言語", "字幕语言"],
  "System language": ["시스템 언어", "システム言語", "系统语言"],
  "English": ["영어", "英語", "英语"],
  "Korean": ["한국어", "韓国語", "韩语"],
  "Japanese": ["일본어", "日本語", "日语"],
  "Chinese (Simplified)": ["중국어(간체)", "中国語(簡体字)", "简体中文"],
  "Chinese (Traditional)": ["중국어(번체)", "中国語(繁体字)", "繁体中文"],
  "Other language": ["기타 언어", "その他の言語", "其他语言"],
  "Language code": ["언어 코드", "言語コード", "语言代码"],
  "French": ["프랑스어", "フランス語", "法语"],
  "German": ["독일어", "ドイツ語", "德语"],
  "Spanish": ["스페인어", "スペイン語", "西班牙语"],
  "Italian": ["이탈리아어", "イタリア語", "意大利语"],
  "Portuguese": ["포르투갈어", "ポルトガル語", "葡萄牙语"],
  "Save SRT files in": ["SRT 저장 위치", "SRTの保存先", "SRT 保存位置"],
  "Same folder as the video": ["영상과 같은 폴더", "動画と同じフォルダ", "与视频相同的文件夹"],
  "Use a full path or ~/Movies/Subtitles. Files marked -wip- resume automatically.": [
    "절대 경로나 ~/Movies/Subtitles 형식으로 입력하세요. 파일명에 -wip-가 있으면 자동으로 이어서 작업합니다.",
    "絶対パスか ~/Movies/Subtitles の形式で入力します。ファイル名に -wip- が付いた作業は自動で再開します。",
    "请输入绝对路径或使用 ~/Movies/Subtitles 格式。会自动继续生成文件名带有 -wip- 的字幕。"
  ],
  "Engines": ["엔진", "エンジン", "引擎"],
  "Transcription": ["받아쓰기", "文字起こし", "语音识别"],
  "Translation": ["번역", "翻訳", "翻译"],
  "Spoken language": ["음성 언어", "音声言語", "语音语言"],
  "Auto (installed models) or en, ko, ja, zh": ["자동(설치된 모델) 또는 en, ko, ja, zh", "自動(インストール済み) または en, ko, ja, zh", "自动(已安装模型) 或 en, ko, ja, zh"],
  "External program / MLX": ["외부 프로그램 / MLX", "外部プログラム / MLX", "外部程序 / MLX"],
  "Speech worker": ["받아쓰기 프로그램", "音声認識プログラム", "语音识别程序"],
  "Text worker": ["번역 프로그램", "翻訳プログラム", "翻译程序"],
  "Full executable path": ["실행 파일의 절대 경로", "実行ファイルの絶対パス", "可执行文件的绝对路径"],
  "Built-in engines run on this Mac. Apple requires installed language models.": [
    "기본 제공 엔진은 이 Mac에서 실행됩니다. Apple 엔진은 언어 모델을 설치해야 합니다.",
    "内蔵エンジンはこのMac上で動作します。Appleのエンジンには言語モデルのインストールが必要です。",
    "内置引擎在这台 Mac 上运行。使用 Apple 引擎前需安装语言模型。"
  ],
  "Only choose trusted programs. A speech worker receives audio, and a translation worker receives text. They may send data to other services.": [
    "신뢰할 수 있는 프로그램만 선택하세요. 받아쓰기 프로그램에는 오디오가, 번역 프로그램에는 텍스트가 전달됩니다. 프로그램이 이를 외부 서비스로 전송할 수 있습니다.",
    "信頼できるプログラムのみを選んでください。音声認識には音声、翻訳にはテキストが渡されます。これらのプログラムが外部サービスにデータを送信する場合があります。",
    "请只选择可信的程序。语音识别程序会收到音频，翻译程序会收到文本。这些程序可能将数据发送到其他服务。"
  ],
  "Find Homebrew installation": ["Homebrew 설치 경로 자동 탐색", "Homebrewの場所を自動検出", "自动查找 Homebrew 安装位置"],
  "To apply changes to the current video, choose Generate or resume subtitles in the Plugin menu.": [
    "현재 영상에 변경 사항을 적용하려면 플러그인 메뉴에서 '자막 생성 또는 이어서 작업'을 선택하세요.",
    "再生中の動画に変更を適用するには、プラグインメニューで「字幕を作成または再開」を選んでください。",
    "要将更改应用到当前视频，请在插件菜单中选择“生成或继续生成字幕”。"
  ],

  "Generate or resume subtitles": ["자막 생성 또는 이어서 작업", "字幕を作成または再開", "生成或继续生成字幕"],
  "Download Apple Speech model and resume": [
    "Apple Speech 모델 다운로드 후 이어서 작업", "Apple Speechモデルをダウンロードして再開", "下载 Apple Speech 模型并继续"
  ],
  "Show subtitle progress": ["자막 진행 상황 보기", "字幕の進捗を表示", "查看字幕生成进度"],
  "Stop and keep progress": ["중지하고 진행 상황 저장", "進捗を保存して停止", "停止并保存进度"],
  "Select Apple Speech in Subtitler preferences first.": [
    "먼저 Subtitler 설정에서 Apple Speech를 선택하세요.",
    "先にSubtitlerの設定でApple Speechを選んでください。",
    "请先在 Subtitler 设置中选择 Apple Speech。"
  ],
  "Open a local video to begin.": ["이 Mac의 영상 파일을 여세요.", "ローカルの動画を開いてください。", "请打开本地视频。"],
  "Select an audio track in a local video.": [
    "이 Mac의 영상 파일에서 오디오 트랙을 선택하세요.", "ローカル動画の音声トラックを選んでください。", "请在本地视频中选择音轨。"
  ],
  "Chinese": ["중국어", "中国語", "中文"],
  "Detected {0}": ["{0} 감지", "{0}を検出", "检测到{0}"],
  "Generated {0} subtitles": ["자막 {0}개 생성 완료", "字幕を{0}件作成しました", "已生成 {0} 条字幕"],
  "Loaded existing subtitles": ["기존 자막을 불러왔습니다", "既存の字幕を読み込みました", "已加载已有字幕"],
  "Detecting spoken language...": ["음성 언어 감지 중...", "音声の言語を判定中...", "正在检测语音的语言..."],
  "The spoken language matches the target.": [
    "음성 언어와 자막 언어가 같습니다.", "音声と字幕の言語が同じです。", "语音和字幕语言相同。"
  ],
  "No speech found.": ["음성을 찾지 못했습니다.", "発話が見つかりませんでした。", "未检测到语音。"],
  "Subtitles ready: {0}": ["자막 생성 완료: {0}", "字幕の作成が完了しました: {0}", "字幕已生成: {0}"],
  "Subtitler: {0}% processed, {1} subtitles": [
    "Subtitler: {0}% 처리, 자막 {1}개", "Subtitler: {0}% 処理済み、字幕 {1} 件", "Subtitler: 已处理 {0}%，共 {1} 条字幕"
  ],
  "Stopped. Completed sections are saved.": [
    "작업을 중지하고 완료된 구간을 저장했습니다.", "作成を停止し、完了した区間を保存しました。", "已停止并保存已完成的片段。"
  ],
  "Helper exited unexpectedly ({0}).": [
    "보조 프로그램이 예기치 않게 종료됐습니다 ({0}).", "ヘルパーが予期せず終了しました ({0})。", "辅助程序意外退出 ({0})。"
  ],

  // Helper diagnostics use the same templates as Failure in Sources/.
  "Use a language code such as en, ko, ja or zh-Hans.": [
    "en, ko, ja, zh-Hans 같은 언어 코드를 입력하세요.",
    "en、ko、ja、zh-Hansなどの言語コードを入力してください。",
    "请输入语言代码，例如 en、ko、ja 或 zh-Hans。"
  ],
  "Open a local video and use an absolute output directory.": [
    "이 Mac의 영상을 열고 저장 폴더를 절대 경로로 지정하세요.",
    "ローカル動画を開き、保存先を絶対パスで指定してください。",
    "请打开本地视频并使用绝对路径指定保存文件夹。"
  ],
  "The input must be a local media file.": [
    "이 Mac에 있는 미디어 파일을 선택하세요.", "ローカルのメディアファイルを選んでください。", "请选择本地媒体文件。"
  ],
  "The media moved or changed. Open it again to resume.": [
    "파일이 이동되거나 변경됐습니다. 다시 열면 이어서 작업합니다.",
    "ファイルが移動または変更されました。再開するにはもう一度開いてください。",
    "文件已移动或更改。请重新打开以继续。"
  ],
  "Cannot open the subtitle job lock.": [
    "자막 작업 잠금 파일을 열 수 없습니다.", "字幕作成のロックファイルを開けません。", "无法打开字幕任务的锁文件。"
  ],
  "This audio track is already being subtitled in another window.": [
    "다른 창에서 이 오디오 트랙의 자막을 만들고 있습니다.",
    "別のウインドウでこの音声トラックの字幕を作成中です。",
    "另一个窗口正在为此音轨生成字幕。"
  ],
  "A work file exists without its checkpoint. Move it aside to start again.": [
    "임시 자막의 진행 기록이 없습니다. 새로 시작하려면 임시 자막을 다른 곳으로 옮기세요.",
    "作業中の字幕に対応する進捗記録がありません。最初から作成するには、その字幕ファイルを別の場所に移動してください。",
    "临时字幕缺少进度记录。请先将其移到其他位置再重新开始。"
  ],
  "Cannot identify the selected audio stream.": [
    "선택한 오디오 스트림을 확인할 수 없습니다.", "選択中の音声ストリームを特定できません。", "无法识别所选音频流。"
  ],
  "Install FFmpeg or set its full path in Subtitler preferences.": [
    "FFmpeg를 설치하거나 Subtitler 설정에 절대 경로를 입력하세요.",
    "FFmpegをインストールするか、Subtitlerの設定に絶対パスを入力してください。",
    "请安装 FFmpeg 或在 Subtitler 设置中填写其绝对路径。"
  ],
  "FFmpeg could not decode the selected audio track.": [
    "FFmpeg가 선택한 오디오 트랙을 디코딩하지 못했습니다.",
    "FFmpegで選択中の音声トラックをデコードできませんでした。",
    "FFmpeg 无法解码所选音轨。"
  ],
  "Voice detection failed.": ["음성 구간 감지에 실패했습니다.", "発話区間を検出できませんでした。", "语音片段检测失败。"],
  "Cannot detect speech. Set the spoken language in preferences and check the Apple Speech model.": [
    "음성을 감지하지 못했습니다. 설정에서 음성 언어를 지정하고 Apple Speech 모델을 확인하세요.",
    "音声を検出できません。設定で音声言語を指定し、Apple Speechモデルを確認してください。",
    "无法检测语音。请在设置中指定语音语言并检查 Apple Speech 模型。"
  ],
  "Missing spoken language.": ["음성 언어 정보가 없습니다.", "音声の言語情報がありません。", "缺少语音的语言信息。"],
  "Apple Speech does not support {0} on this Mac. Select an external speech worker.": [
    "이 Mac의 Apple Speech는 {0} 언어를 지원하지 않습니다. 외부 받아쓰기 프로그램을 선택하세요.",
    "このMacのApple Speechは{0}に対応していません。外部の文字起こしプログラムを選択してください。",
    "这台 Mac 上的 Apple Speech 不支持 {0}。请选择外部语音识别程序。"
  ],
  "Missing {0} model. Choose Download Apple Speech model and resume in the Plugin menu.": [
    "{0} 모델이 없습니다. 플러그인 메뉴에서 'Apple Speech 모델 다운로드 후 이어서 작업'을 선택하세요.",
    "{0}のモデルがありません。プラグインメニューで「Apple Speechモデルをダウンロードして再開」を選んでください。",
    "缺少 {0} 模型。请在插件菜单中选择“下载 Apple Speech 模型并继续”。"
  ],
  "Apple Speech does not accept 16 kHz audio on this Mac.": [
    "이 Mac의 Apple Speech는 16 kHz 오디오를 지원하지 않습니다.",
    "このMacのApple Speechは16 kHzの音声に対応していません。",
    "这台 Mac 上的 Apple Speech 不支持 16 kHz 音频。"
  ],
  "Cannot prepare audio for Apple Speech.": [
    "Apple Speech에 전달할 오디오를 준비하지 못했습니다.", "Apple Speech用の音声を準備できません。", "无法为 Apple Speech 准备音频。"
  ],
  "Download {0} and {1} in System Settings > General > Language & Region > Translation Languages.": [
    "시스템 설정 > 일반 > 언어 및 지역 > 번역 언어에서 {0}, {1} 언어팩을 다운로드하세요.",
    "システム設定 > 一般 > 言語と地域 > 翻訳言語で{0}と{1}をダウンロードしてください。",
    "请在系统设置 > 通用 > 语言与地区 > 翻译语言中下载 {0} 和 {1}。"
  ],
  "Apple Translation does not support {0} to {1}. Select an external engine.": [
    "Apple Translation은 {0}에서 {1}로 번역할 수 없습니다. 외부 엔진을 선택하세요.",
    "Apple Translationは{0}から{1}への翻訳に対応していません。外部エンジンを選んでください。",
    "Apple Translation 不支持从 {0} 翻译到 {1}。请选择外部引擎。"
  ],
  "Apple Translation failed ({0} to {1}). {2}": [
    "Apple Translation이 {0}에서 {1}로 번역하지 못했습니다. {2}",
    "Apple Translationで{0}から{1}への翻訳に失敗しました。{2}",
    "Apple Translation 无法从 {0} 翻译到 {1}。{2}"
  ],
  "The translation engine returned no text.": [
    "번역 결과가 비어 있습니다.", "翻訳結果が空です。", "翻译结果为空。"
  ],
  "Select an executable by its absolute path in Subtitler preferences.": [
    "Subtitler 설정에 실행 파일의 절대 경로를 입력하세요.",
    "Subtitlerの設定に実行ファイルの絶対パスを入力してください。",
    "请在 Subtitler 设置中填写可执行文件的绝对路径。"
  ],
  "The external engine stopped or returned an invalid reply.": [
    "외부 엔진이 중지되었거나 올바르지 않은 응답을 보냈습니다.",
    "外部エンジンが停止したか、無効な応答を返しました。",
    "外部引擎已停止或返回了无效的响应。"
  ],
  "External engine reply has no text.": [
    "외부 엔진 응답에 텍스트가 없습니다.", "外部エンジンの応答にテキストがありません。", "外部引擎的响应中没有文本。"
  ],
  "External engine: {0}": ["외부 엔진: {0}", "外部エンジン: {0}", "外部引擎: {0}"],
  "Unknown speech recognition engine.": ["알 수 없는 받아쓰기 엔진입니다.", "不明な音声認識エンジンです。", "未知的语音识别引擎。"],
  "Unknown translation engine.": ["알 수 없는 번역 엔진입니다.", "不明な翻訳エンジンです。", "未知的翻译引擎。"]
};

function translate(language, template, ...args) {
  const row = phrases[template];
  const pattern = row && row[languages.indexOf(language)] || template;
  return pattern.replace(/\{(\d+)\}/g, (slot, index) => args[index] ?? slot);
}

// IINA loads a CommonJS module in the player and a classic script in the settings web view.
if (typeof module !== "undefined") module.exports = { translate, languages, phrases };
