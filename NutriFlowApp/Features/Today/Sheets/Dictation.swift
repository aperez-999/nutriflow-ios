import AVFoundation
import Speech

/// Speech to text for "Say it": what's said shows as it's heard, and stops on Done or after a
/// pause. Recognised on the phone where the language allows it.
@Observable final class Dictation {
    private(set) var isListening = false
    /// What's been heard since `start`.
    private(set) var heard = ""
    private(set) var errorMessage: String?

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    func start() async {
        errorMessage = nil
        guard await Self.allowed() else {
            errorMessage = "Allow the microphone and speech recognition in Settings to say what you ate. Typing works too."
            return
        }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            errorMessage = "Speech recognition isn’t available right now. Type it instead."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            let input = engine.inputNode
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0), block: Self.feeding(request))
            engine.prepare()
            try engine.start()
            self.request = request
            heard = ""
            isListening = true
            task = recognizer.recognitionTask(with: request, resultHandler: Self.handling(self))
        } catch {
            stop()
            errorMessage = "The microphone couldn’t start. Type it instead."
        }
    }

    func stop() {
        guard engine.isRunning || task != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func update(_ text: String?, done: Bool) {
        if let text { heard = text }
        if done { stop() }
    }

    // The audio and the recogniser call back on their own threads, never the main one.

    private nonisolated static func feeding(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        nonisolated(unsafe) let request = request
        return { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func handling(_ dictation: Dictation) -> (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        { result, error in
            let text = result?.bestTranscription.formattedString
            let done = error != nil || result?.isFinal == true
            Task { @MainActor in dictation.update(text, done: done) }
        }
    }

    private nonisolated static func allowed() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}
