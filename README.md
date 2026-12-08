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

## 网页版（docs/，推荐）

已部署到 https://lgccrush.github.io/thaitalk/ ，用 iPhone Safari 打开后「添加到主屏幕」。

- 走 **Vertex AI**，费用从 Google Cloud 账单赠金里扣，不需要 AI Studio 预付费。
- 网页用口令向 `token-server/`（Cloud Run，asia-southeast1）换取约 30～60 分钟有效的临时 OAuth token，再直连 Vertex（global）：
  - 理解需求、听写和判断：`gemini-3-flash-preview`（thinkingLevel low；听写一步不带对话背景，防止脑补）
  - 泰语朗读：`gemini-2.5-flash-lite-preview-tts`
- 流程靠按钮推进：我说中文 →【我说完了】→ 看 AI 的理解 →【发送】朗读泰语 → 对方说 →【对方说完了，翻译】→ 完成 / 接着问 / 需要我确认 / 没听清。泰语气泡可点击重播。
- token 服务使用专用服务账号 `thaitalk-token@…`，只有 `roles/aiplatform.user` 权限；口令保存在部署环境变量里，本机副本在 `~/.config/thaitalk/passphrase`。

重新部署 token 服务：

```bash
cd token-server
gcloud run deploy thaitalk-token --source . --project project-8e5dceea-bf9c-447e-aeb --region asia-southeast1 \
  --service-account thaitalk-token@project-8e5dceea-bf9c-447e-aeb.iam.gserviceaccount.com \
  --env-vars-file <含 PASSPHRASE/VERTEX_PROJECT/VERTEX_LOCATION/ALLOWED_ORIGINS 的 yaml> \
  --allow-unauthenticated --max-instances 1 --memory 256Mi
```

原生 iOS 工程（ThaiTalk/）目前仍用 AI Studio API Key，还没改成 Vertex。
