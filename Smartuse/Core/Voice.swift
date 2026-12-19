import AVFoundation
import Speech
import SwiftUI

/// Every recording is user initiated, on-device, and limited to one utterance.
@MainActor
final class Voice: ObservableObject {
    @Published private(set) var active = false
    @Published var issue: String?
    private var engine: AVAudioEngine?
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var timeout: Task<Void, Never>?
    private var generation = 0
    private var last = ""
    private var finish: ((String) -> Void)?

    func stop() {
        generation += 1
        timeout?.cancel()
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        finish = nil
        last = ""
        if active { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        active = false
    }

    private func submit() {
        let (value, callback) = (last, finish)
        stop()
        if !value.isEmpty { callback?(value) }
        else { issue = L10n.t("목소리를 듣지 못했어요. 다시 시도하거나 글로 입력해 주세요.", "I didn’t catch that. Try again or type a command.") }
    }

    func toggle(update: @escaping (String) -> Void, submit: @escaping (String) -> Void) {
        if active { self.submit(); return }
        let id = generation
        active = true
        issue = nil
        finish = submit
        Task { [self] in
            guard let recognizer = SFSpeechRecognizer(locale: L10n.locale),
                  recognizer.supportsOnDeviceRecognition else {
                issue = L10n.t("기기 내 한국어 인식을 지원하지 않아요. 글로 입력해 주세요.", "On-device English recognition is unavailable. Please type a command.")
                stop()
                return
            }
            let status: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { c in
                SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
            }
            guard id == generation else { return }
            let granted = await AVAudioApplication.requestRecordPermission()
            guard id == generation else { return }
            guard status == .authorized && granted else {
                issue = L10n.t("설정에서 음성 인식과 마이크를 허용한 뒤 다시 시도해 주세요.", "Allow Speech Recognition and Microphone in Settings, then try again.")
                stop()
                return
            }
            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.record, mode: .measurement, options: [])
                try audio.setActive(true)
                let engine = AVAudioEngine()
                let input = engine.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else { throw Issue.invalid }
                let req = SFSpeechAudioBufferRecognitionRequest()
                req.requiresOnDeviceRecognition = true
                req.shouldReportPartialResults = true
                req.taskHint = .confirmation
                self.request = req
                input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                    req.append(buffer)
                }
                self.engine = engine
                task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                    Task { @MainActor in
                        guard let self, id == self.generation else { return }
                        if let result {
                            let value = result.bestTranscription.formattedString
                            self.last = value
                            update(value)
                            if result.isFinal { self.submit(); return }
                            self.deadline(1_600, id: id)
                        }
                        if error != nil {
                            self.stop()
                            self.issue = L10n.t("한국어 음성 인식을 시작할 수 없어요. 글로 입력해 주세요.", "Can’t start English speech recognition. Please type a command.")
                        }
                    }
                }
                engine.prepare()
                try engine.start()
                deadline(12_000, id: id)
            } catch {
                stop()
                issue = L10n.t("마이크를 사용할 수 없어요.", "The microphone is unavailable.")
            }
        }
    }

    private func deadline(_ milliseconds: Int, id: Int) {
        timeout?.cancel()
        timeout = Task {
            do { try await Task.sleep(for: .milliseconds(milliseconds)) } catch { return }
            if generation == id { submit() }
        }
    }
}
