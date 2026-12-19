#if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
import AppIntents
import AVFoundation
import Combine
import UIKit
import Vision
@preconcurrency import ScreenCaptureKit

/// One session is local to the sheet. Only geometric hints are spoken, never the screen text.
@available(iOS 27.0, *)
@MainActor final class GuideSession: NSObject, ObservableObject, @preconcurrency AVSpeechSynthesizerDelegate {
    @Published private(set) var running = false
    @Published private(set) var message = ""
    private let voice = AVSpeechSynthesizer()
    private var source: GuideCapture?
    private var pointer: GuidePointer?
    private var query = ""
    private var gain: CGFloat = 0.78
    private var size: CGSize = .zero
    private var deadline: ContinuousClock.Instant = .now
    private var limit: Task<Void, Never>?
    private var analysis: Task<Void, Never>?
    private var frame: CVPixelBuffer?
    private var revision = 0
    private var lastChange: ContinuousClock.Instant = .now
    private var reading = false
    private var moving = false
    private var ownsAudio = false
    private var allowClick = false
    private var displayTime: Double?
    private var window: GuidePolicy.ClickWindow?
    fileprivate static weak var pending: GuideSession?

    func start(query: String, pointer: GuidePointer?, gain: CGFloat, allowClick: Bool) {
        guard !running, GuidePolicy.accepts(query), pointer?.ready != false else { return }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              SCContentSharingPicker.shared.isAvailable else {
            message = L10n.t("화면 공유를 시작할 수 없어요. 기기 제한이나 다른 공유 세션을 확인해 주세요.",
                             "Screen sharing is unavailable. Check device restrictions and other sharing sessions.")
            return
        }
        stopSpeech()
        self.query = query
        self.pointer = pointer
        self.gain = gain
        self.allowClick = pointer != nil && allowClick
        size = scene.screen.bounds.size
        running = true
        message = L10n.t("시스템 창에서 전체 화면 공유를 선택하세요.", "Choose Share Entire Screen in the system prompt.")
        let capture = GuideCapture(owner: self)
        source = capture
        expire(in: 30)
        capture.present()
    }

    fileprivate func didStart() {
        guard running else { return }
        guard UIApplication.shared.applicationState != .background else {
            return stop(L10n.t("Smartuse에서 공유를 시작한 뒤 앱을 바꿔 주세요.", "Start sharing in Smartuse before switching apps."))
        }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers])
            try audio.setActive(true)
            ownsAudio = true
        } catch {
            return stop(L10n.t("음성 안내를 준비하지 못했어요. 다른 오디오 앱을 확인해 주세요.",
                               "Couldn’t start spoken guidance. Check other apps using audio."))
        }
        message = L10n.t("지금 원하는 앱으로 전환하세요. 화면이 멈추면 글자를 찾아 위치를 알려 드려요.",
                         "Switch to the other app now. When the screen settles, you’ll hear where the text is.")
        expire(in: 20)
    }

    func enteredBackground() {
        guard running, !reading else { return }
        guard ownsAudio, source?.stream?.isCapturing == true else {
            return stop(L10n.t("공유 준비가 끝난 뒤 앱을 바꿔 주세요.", "Wait until sharing starts before switching apps."))
        }
        reading = true
        expire(in: 12)
        analysis = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            var checked = -1
            while !Task.isCancelled, let self, self.canRead {
                if let frame = self.frame, self.revision != checked,
                   self.lastChange.duration(to: .now) >= .milliseconds(350) {
                    checked = self.revision
                    let text = self.query
                    let result = await Task.detached(priority: .userInitiated) {
                        Self.inspect(frame, for: text)
                    }.value
                    guard !Task.isCancelled, self.canRead else { return }
                    // Don't announce a target if the user navigated during OCR.
                    if self.revision == checked, result != .missing {
                        self.resolve(result)
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    func enteredForeground() {
        if reading { stop(L10n.t("앱으로 돌아와서 안내를 중단했어요.", "Guidance stopped when you returned to Smartuse.")) }
    }

    private var canRead: Bool {
        reading && running && ContinuousClock.now < deadline && source?.stream?.isCapturing == true
            && UIApplication.shared.isProtectedDataAvailable
            && UIApplication.shared.applicationState == .background
    }

    fileprivate func received(_ pixels: CVPixelBuffer, displayTime: Double?) {
        guard reading, !moving else { return }
        let ratio = CGFloat(CVPixelBufferGetWidth(pixels)) / CGFloat(CVPixelBufferGetHeight(pixels))
        guard abs(ratio - size.width / size.height) < 0.03 else {
            return stop(L10n.t("세로 화면에서 다시 시도해 주세요.", "Try again in portrait orientation."))
        }
        frame = pixels
        self.displayTime = displayTime
        revision &+= 1
        lastChange = .now
    }

    nonisolated private static func inspect(_ pixels: CVPixelBuffer, for text: String) -> GuidePolicy.Decision {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = L10n.english ? ["en-US", "ko-KR"] : ["ko-KR", "en-US"]
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up).perform([request])
        } catch { return .restricted }
        let lines = (request.results ?? []).compactMap { observation -> GuidePolicy.Line? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let box = observation.boundingBox
            return GuidePolicy.Line(text: candidate.string, confidence: candidate.confidence,
                                    box: CGRect(x: box.minX, y: 1 - box.maxY,
                                                width: box.width, height: box.height))
        }
        return GuidePolicy.locate(text, in: lines)
    }

    private func resolve(_ result: GuidePolicy.Decision) {
        guard canRead else { return }
        switch result {
        case .missing: return
        case .ambiguous: stop(L10n.t("같은 글자가 여러 개이거나 인식이 불확실해요.", "There are multiple matches, or the text is unclear."), speak: true)
        case .restricted: stop(L10n.t("이 화면은 안전하게 안내하기 어려워요.", "I can’t safely guide you on this screen."), speak: true)
        case .target(let target):
            let direction = GuidePolicy.description(of: target)
            guard let pointer else { return stop(direction, speak: true) }
            moving = true
            frame = nil
            pointer.point(at: target, size: size, gain: gain, whileAllowed: { [weak self] in
                self?.canRead == true
            }, finished: { [weak self] ok in
                guard let self, self.canRead else { return }
                if ok && self.allowClick {
                    self.moving = false
                    self.window = GuidePolicy.ClickWindow(target: target)
                    Self.pending = self
                    self.expire(in: 8)
                    self.announce(L10n.t("포인터를 확인하세요. ", "Check the pointer. ") + direction)
                } else {
                    self.stop(ok ? direction : direction + L10n.t(" 포인터 이동은 확인되지 않았어요.",
                                                                  " I couldn’t confirm the pointer moved."), speak: true)
                }
            })
        }
    }

    fileprivate func reserveClick() throws -> UUID {
        guard Self.pending === self, canRead, allowClick, pointer?.ready == true,
              let ticket = window?.reserve() else { throw ClickFailure.unavailable }
        voice.stopSpeaking(at: .immediate)
        return ticket
    }

    fileprivate func cancelClick(_ ticket: UUID, reason: String) {
        if window?.ticket == ticket { stop(reason) }
    }

    /// Require a real post-confirmation frame. A cached image, even if unchanged, cannot authorize a click.
    fileprivate func confirmClick(_ ticket: UUID) async throws {
        let confirmedAt = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        let waitUntil = ContinuousClock.now.advanced(by: .seconds(2))
        while ContinuousClock.now < waitUntil, canRead, window?.ticket == ticket {
            try Task.checkCancellation()
            let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
            if let stamp = displayTime, stamp > confirmedAt, stamp <= now,
               lastChange.duration(to: .now) >= .milliseconds(350), let frame {
                let before = revision
                let text = query
                let result = await Task.detached(priority: .userInitiated) {
                    Self.inspect(frame, for: text)
                }.value
                try Task.checkCancellation()
                let age = CMClockGetTime(CMClockGetHostTimeClock()).seconds - stamp
                guard let pointer, pointer.ready, Self.pending === self, canRead,
                      window?.consume(ticket: ticket, recheck: result,
                                      fresh: revision == before && (0...1.5).contains(age)) == true
                else { throw ClickFailure.changed }
                // Consume the only ticket before the first asynchronous write.
                Self.pending = nil
                let acknowledged = await pointer.clickOnce { [weak self] in
                    guard let self else { return false }
                    let currentAge = CMClockGetTime(CMClockGetHostTimeClock()).seconds - stamp
                    return self.canRead && self.window?.ticket == ticket && self.window?.spent == true
                        && self.revision == before && (0...1.5).contains(currentAge) && !Task.isCancelled
                }
                guard acknowledged, window?.ticket == ticket else { throw ClickFailure.uncertain }
                stop(L10n.t("보드가 한 번 클릭했다고 응답했어요.", "The board reported one click."))
                return
            }
            try await Task.sleep(for: .milliseconds(60))
        }
        throw ClickFailure.changed
    }

    private func expire(in seconds: Int) {
        limit?.cancel()
        deadline = ContinuousClock.now.advanced(by: .seconds(seconds))
        limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            let note: String
            if self.window?.spent == true { note = L10n.t("클릭 결과를 확인하지 못했어요. 화면을 확인하세요.",
                                                          "I couldn’t confirm the click. Check your screen.") }
            else if self.window != nil { note = L10n.t("클릭 대기 시간이 끝났어요.", "The time to confirm a click has expired.") }
            else { note = L10n.t("시간 안에 안내를 마치지 못했어요.", "Guidance timed out.") }
            self.stop(note, speak: self.reading)
        }
    }

    func stop(_ note: String = L10n.t("안내를 중단했어요.", "Guidance stopped."), speak: Bool = false) {
        if Self.pending === self { Self.pending = nil }
        allowClick = false
        window = nil
        displayTime = nil
        running = false
        reading = false
        moving = false
        limit?.cancel()
        analysis?.cancel()
        frame = nil
        query = ""
        source?.end()
        source = nil
        pointer?.disconnect()
        pointer = nil
        message = note
        guard speak, ownsAudio else { return stopSpeech() }
        announce(note)
    }

    private func announce(_ note: String) {
        let utterance = AVSpeechUtterance(string: note)
        utterance.voice = AVSpeechSynthesisVoice(language: L10n.speechID)
        voice.delegate = self
        voice.speak(utterance)
    }

    private func stopSpeech() {
        voice.stopSpeaking(at: .immediate)
        if ownsAudio {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            ownsAudio = false
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !running { stopSpeech() }
    }
}

/// A fresh observer per approval keeps late callbacks isolated from the next request.
@available(iOS 27.0, *)
@MainActor private final class GuideCapture: NSObject, SCContentSharingPickerObserver, SCStreamDelegate, SCStreamOutput {
    private weak var owner: GuideSession?
    private let picker = SCContentSharingPicker.shared
    private(set) var stream: SCStream?

    init(owner: GuideSession) { self.owner = owner }

    func present() {
        var config = SCContentSharingPickerConfiguration()
        config.showsMicrophoneControl = false
        config.showsCameraControl = false
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        picker.present()
    }

    func end() {
        owner = nil
        picker.remove(self)
        picker.isActive = false
        if let current = stream {
            stream = nil
            Task { try? await current.stopCapture() }
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in owner?.stop(L10n.t("화면 공유를 취소했어요.", "Screen sharing canceled.")) }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in owner?.stop(L10n.t("공유 창을 열지 못했어요.", "Couldn’t open the sharing prompt.")) }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                                          for stream: SCStream?) {
        Task { @MainActor in await start(filter) }
    }

    private func start(_ filter: SCContentFilter) async {
        guard let owner else { return }
        let size = filter.contentRect.size
        guard stream == nil, filter.style == .display, !filter.isMicrophoneEnabled, !filter.isCameraEnabled,
              size.width > 0, size.height > size.width else {
            return owner.stop(L10n.t("세로 화면에서 전체 화면 공유를 선택하세요.", "In portrait orientation, choose Share Entire Screen."))
        }
        let config = SCStreamConfiguration()
        config.capturesAudio = false
        config.width = Int(800 * size.width / size.height) * 2
        config.height = 1600
        let active = SCStream(filter: filter, configuration: config, delegate: self)
        stream = active
        do {
            try active.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
            try await active.startCapture()
            guard active === stream else { try? await active.stopCapture(); return }
            owner.didStart()
        } catch {
            if active === stream { owner.stop(L10n.t("공유를 시작하지 못했어요. 시스템 창에서 전체 화면 공유를 허용해 주세요.",
                                                     "Couldn’t start sharing. Choose Share Entire Screen in the system prompt.")) }
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in owner?.stop(L10n.t("시스템에서 화면 공유를 종료했어요.", "The system ended screen sharing.")) }
    }

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                            of type: SCStreamOutputType) {
        // Registered on the main queue above. Only retain the most recent complete frame.
        MainActor.assumeIsolated {
            guard stream === self.stream, type == .screen,
                  let info = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                    as? [[SCStreamFrameInfo: Any]],
                  let entry = info.first, let raw = entry[.status] as? Int,
                  let status = SCFrameStatus(rawValue: raw) else { return }
            if status == .blank || status == .suspended || status == .stopped {
                owner?.stop(L10n.t("화면이 가려져서 안내를 중단했어요.", "Guidance stopped because the screen isn’t visible."))
                return
            }
            guard sampleBuffer.isValid, status == .complete || status == .started,
                  let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            if let orientation = entry[.videoOrientation] as? Int, orientation != 1 {
                owner?.stop(L10n.t("세로 화면에서만 안내할 수 있어요.", "Guidance is available only in portrait orientation."))
                return
            }
            let timestamp = (entry[.displayTime] as? NSNumber).map {
                CMClockMakeHostTimeFromSystemUnits($0.uint64Value).seconds
            }
            owner?.received(pixels, displayTime: timestamp)
        }
    }
}

@available(iOS 27.0, *)
private enum ClickFailure: LocalizedError {
    case unavailable, changed, uncertain
    var errorDescription: String? {
        switch self {
        case .unavailable: return L10n.t("이 앱 프로세스에 클릭 대기 중인 화면 가이드가 없어요.",
                                         "No Screen Guide session is waiting for a click in this app process.")
        case .changed: return L10n.t("같은 위치에서 항목을 다시 확인하지 못해 클릭을 중단했어요.",
                                     "Click canceled. The same item couldn’t be verified at its original location.")
        case .uncertain: return L10n.t("클릭 결과를 확인하지 못했어요. 다시 시도하기 전에 화면을 확인하세요.",
                                       "The click couldn’t be confirmed. Check the screen before trying again.")
        }
    }
}

/// A Shortcuts action with no input parameters, URL entry point or cross-process state.
@available(iOS 27.0, *)
struct SmartusePointerClick: AppIntent {
    static let title: LocalizedStringResource = "가리킨 위치 한 번 클릭"
    static var supportedModes: IntentModes { .background }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard systemContext.currentMode == .background, let session = GuideSession.pending else {
            throw ClickFailure.unavailable
        }
        let ticket = try session.reserveClick()
        do {
            let prompt = LocalizedStringResource(
                "포인터가 원하는 위치에 있나요? 현재 위치를 한 번 클릭합니다.", locale: L10n.locale
            )
            try await requestConfirmation(dialog: IntentDialog(prompt))
            try Task.checkCancellation()
            try await session.confirmClick(ticket)
        } catch {
            let reason = (error as? ClickFailure)?.errorDescription ?? L10n.t("클릭을 취소했어요.", "Click canceled.")
            session.cancelClick(ticket, reason: reason)
            throw error
        }
        let response = LocalizedStringResource("보드가 한 번 클릭했다고 응답했어요.", locale: L10n.locale)
        return .result(dialog: IntentDialog(response))
    }
}
#endif
