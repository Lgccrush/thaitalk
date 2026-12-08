import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("粘贴 Gemini API Key", text: $settings.apiKey)
                } header: {
                    Text("Gemini API Key")
                } footer: {
                    Text("在 aistudio.google.com 创建，仅保存在本机。")
                }

                Section("AI 声音") {
                    Picker("声音", selection: $settings.maleVoice) {
                        Text("男声（ครับ）").tag(true)
                        Text("女声（ค่ะ）").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("AI 说话时暂停收音", isOn: $settings.muteMicWhileSpeaking)
                } footer: {
                    Text("开着更稳，可以防止 AI 听到扬声器里自己的声音；关掉后对方可以随时插话打断 AI。")
                }

                Section("模型（一般不用改）") {
                    LabeledContent("实时语音") {
                        TextField("", text: $settings.liveModel).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("字幕翻译") {
                        TextField("", text: $settings.translateModel).multilineTextAlignment(.trailing)
                    }
                    Button("恢复默认") {
                        settings.liveModel = AppSettings.defaultLiveModel
                        settings.translateModel = AppSettings.defaultTranslateModel
                    }
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
