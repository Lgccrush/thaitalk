import AVFoundation

/// 麦克风采集（16kHz PCM16 上送）+ 扬声器播放（24kHz PCM16 下行），开启系统回声消除。
final class AudioIO {
    /// 在音频线程回调，每块约 100ms。
    var onMicChunk: ((Data) -> Void)?
    var muteWhilePlaying = true

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let playFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
    private let sendFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?
    private var micBuffer = Data()

    private let lock = NSLock()
    private var pendingBuffers = 0
    private var lastIdle = Date.distantPast
    private var running = false

    /// 正在播放，或刚播完 0.4 秒内（留出扬声器余音）。
    var isPlaying: Bool {
        lock.lock(); defer { lock.unlock() }
        return pendingBuffers > 0 || Date().timeIntervalSince(lastIdle) < 0.4
    }

    func start() throws {
        #if os(iOS)
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker])
        try s.setActive(true)
        #endif

        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(true)

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: playFormat)

        let inFormat = input.outputFormat(forBus: 0)
        converter = AVAudioConverter(from: inFormat, to: sendFormat)
        input.installTap(onBus: 0, bufferSize: 2048, format: inFormat) { [weak self] buf, _ in
            self?.handleMic(buf)
        }

        engine.prepare()
        try engine.start()
        player.play()
        running = true
    }

    func stop() {
        guard running else { return }
        running = false
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        lock.lock(); pendingBuffers = 0; lock.unlock()
    }

    func play(pcm24k data: Data) {
        let frames = data.count / 2
        guard running, frames > 0,
              let buf = AVAudioPCMBuffer(pcmFormat: playFormat, frameCapacity: AVAudioFrameCount(frames)),
              let dst = buf.floatChannelData?[0] else { return }
        buf.frameLength = AVAudioFrameCount(frames)
        data.withUnsafeBytes { raw in
            for i in 0..<frames {
                dst[i] = Float(raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)) / 32768
            }
        }
        lock.lock(); pendingBuffers += 1; lock.unlock()
        player.scheduleBuffer(buf) { [weak self] in self?.bufferDone() }
    }

    /// 被打断时清空待播放音频。
    func flushPlayback() {
        guard running else { return }
        player.stop()
        lock.lock(); pendingBuffers = 0; lastIdle = Date(); lock.unlock()
        player.play()
    }

    private func bufferDone() {
        lock.lock()
        pendingBuffers = max(0, pendingBuffers - 1)
        if pendingBuffers == 0 { lastIdle = Date() }
        lock.unlock()
    }

    private func handleMic(_ buf: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = sendFormat.sampleRate / buf.format.sampleRate
        let cap = AVAudioFrameCount(Double(buf.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: sendFormat, frameCapacity: cap) else { return }
        var consumed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buf
        }
        guard error == nil, out.frameLength > 0, let ch = out.int16ChannelData else { return }

        if muteWhilePlaying && isPlaying {
            micBuffer.removeAll(keepingCapacity: true)
            return
        }
        micBuffer.append(Data(bytes: ch[0], count: Int(out.frameLength) * 2))
        if micBuffer.count >= 3200 { // 100ms @ 16kHz
            onMicChunk?(micBuffer)
            micBuffer.removeAll(keepingCapacity: true)
        }
    }
}
