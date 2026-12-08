import SwiftUI

struct ContentView: View {
    @EnvironmentObject var settings: AppSettings
    @StateObject private var convo = ConversationController()
    @State private var showSettings = false
    @State private var typed = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                phaseBanner
                if !convo.goals.isEmpty { goalsCard }
                transcript
                if let q = convo.pendingQuestion, convo.phase == .askingUser { confirmCard(q) }
                if let r = convo.resultSummary { resultCard(r) }
                bottomBar
            }
            .navigationTitle("泰语代聊")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .disabled(convo.isRunning)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView().environmentObject(settings) }
            .alert("提示", isPresented: Binding(get: { convo.errorMessage != nil },
                                              set: { if !$0 { convo.errorMessage = nil } })) {
                Button("好") { convo.errorMessage = nil }
            } message: {
                Text(convo.errorMessage ?? "")
            }
        }
    }

    // MARK: - 区块

    private var phaseBanner: some View {
        HStack(spacing: 8) {
            Circle().fill(phaseColor).frame(width: 10, height: 10)
            Text(convo.phase.label).font(.subheadline.weight(.semibold))
            Spacer()
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(phaseColor.opacity(0.12))
    }

    private var phaseColor: Color {
        switch convo.phase {
        case .idle: return .gray
        case .connecting: return .yellow
        case .listeningRequest: return .blue
        case .talkingToClerk: return .purple
        case .askingUser: return .orange
        case .finished: return .green
        }
    }

    private var goalsCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("AI 理解的需求").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(convo.goals.enumerated()), id: \.offset) { i, g in
                Text("\(i + 1). \(g)").font(.callout)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.blue.opacity(0.08)))
        .padding(.horizontal).padding(.top, 8)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(convo.entries) { EntryBubble(entry: $0).id($0.id) }
                }
                .padding()
            }
            .onChange(of: convo.entries.last?.text) { _, _ in
                if let id = convo.entries.last?.id {
                    withAnimation { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
            .onChange(of: convo.entries.last?.translation) { _, _ in
                if let id = convo.entries.last?.id { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
    }

    private func confirmCard(_ q: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("需要你确认", systemImage: "questionmark.bubble.fill").font(.headline).foregroundStyle(.orange)
            Text(q).font(.body)
            Text("直接用中文回答，AI 会继续和对方沟通").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.15)))
        .padding(.horizontal).padding(.bottom, 8)
    }

    private func resultCard(_ r: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("沟通结果", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(.green)
            Text(r).font(.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.15)))
        .padding(.horizontal).padding(.bottom, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if convo.isRunning && convo.phase != .connecting {
                HStack {
                    TextField("太吵时可以打字（中文）", text: $typed)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(send)
                    Button("发送", action: send).disabled(typed.isEmpty)
                }
            }
            Button {
                if convo.isRunning { convo.stop() } else { Task { await convo.start(settings: settings) } }
            } label: {
                Label(convo.isRunning ? "结束" : "开始", systemImage: convo.isRunning ? "stop.fill" : "mic.fill")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(convo.isRunning ? .red : .blue)
        }
        .padding()
        .background(.bar)
    }

    private func send() {
        convo.sendText(typed)
        typed = ""
    }
}

struct EntryBubble: View {
    let entry: ChatEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(entry.speaker.title, systemImage: entry.speaker.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            if entry.script == .thai {
                // 泰语：中文译文放大显示，泰文原文小字
                Text(entry.translation ?? "…").font(.body)
                Text(entry.text).font(.footnote).foregroundStyle(.secondary)
            } else {
                Text(entry.text).font(.body)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(tint.opacity(0.08)))
        .opacity(entry.isFinal ? 1 : 0.75)
    }

    private var tint: Color {
        switch entry.speaker {
        case .me: return .blue
        case .aiToClerk: return .purple
        case .clerk: return .teal
        case .aiToMe: return .orange
        case .system: return .gray
        }
    }
}
