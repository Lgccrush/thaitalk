# 泰语代聊（ThaiTalk）

在泰国面对面沟通用的 iOS App：你先用中文说需求，AI 用泰语替你和对方谈，需要你拍板时停下来用中文问你，谈完先道谢再用中文告诉你结果。屏幕上实时显示中文字幕。

## 运行

1. 从 App Store 安装 Xcode（26 或更新版本）。
2. 打开 `ThaiTalk.xcodeproj`（修改了 `project.yml` 后用 `xcodegen generate` 重新生成）。
3. 选中 ThaiTalk target → Signing & Capabilities → Team 选你的 Apple ID。Bundle ID 冲突时把 `com.lee.ThaiTalk` 改成别的。
4. iPhone 用数据线连接 Mac（第一次需要在手机上打开「开发者模式」），选它作为运行目标，按 ⌘R。
   用免费 Apple ID 安装的 App 每 7 天要重新安装一次。
5. 在 App 右上角 ⚙️ 填写 Gemini API Key（[aistudio.google.com](https://aistudio.google.com/apikey) 创建）。

## 结构

| 文件 | 作用 |
|---|---|
| `Prompt.swift` | 系统提示词（流程规则）和 4 个工具：`start_conversation` / `ask_user` / `resume_conversation` / `finish` |
| `GeminiLiveClient.swift` | Gemini Live API WebSocket：上传音频，接收语音、转写和工具调用 |
| `AudioIO.swift` | 麦克风 16k 采集、扬声器 24k 播放；开启系统回声消除；可选在 AI 说话时暂停收音 |
| `Translator.swift` | 把泰语转写翻译成中文（只显示在屏幕上） |
| `ConversationController.swift` | 状态机，并按泰文/中文把转写切分成字幕气泡 |
| `ContentView.swift` / `SettingsView.swift` | 界面 |
