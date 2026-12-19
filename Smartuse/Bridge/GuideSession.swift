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
    @Published private(set) var sharing = false
    @Published private(set) var moves = 0
    @Published private(set) var clicks = 0
    private var queued: GuidePolicy.LiveCommand?
    private var commandID: UUID?
    fileprivate static weak var live: GuideSession?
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
    private var ownsAudio = false
    private var allowClick = false
    private var displayTime: Double?
    private var window: GuidePolicy.ClickWindow?
    fileprivate static weak var pending: GuideSession?

    func start(query: String, pointer: GuidePointer?, gain: CGFloat, allowClick: Bool) {
        guard !running, pointer?.ready != false else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty || GuidePolicy.accepts(trimmed) else { return }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              SCContentSharingPicker.shared.isAvailable else {
            message = L10n.t("화면 공유를 시작할 수 없어요. 기기 제한이나 다른 공유 세션을 확인해 주세요.",
                             "Screen sharing is unavailable. Check device restrictions and other sharing sessions.")
            return
        }
        stopSpeech()
        self.queued = trimmed.isEmpty ? nil : .find(trimmed)
        self.moves = 0
        self.clicks = 0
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
        sharing = true
        Self.live = self
        message = L10n.t("공유 중이에요. 다른 앱으로 전환하세요.", "Sharing is live. Switch to the other app.")
        expire(in: 300)
    }

    func queue(_ input: String) {
        guard sharing, !reading, let command = GuidePolicy.LiveCommand.parse(input) else {
            message = L10n.t("글자나 이동 명령을 확인하세요.", "Check your label or movement command.")
            return
        }
        if command == .stop { return stop() }
        queued = command
        message = L10n.t("준비됐어요. 대상 앱으로 전환하세요.", "Ready. Switch to the target app.")
    }

    func enteredBackground() {
        guard running, !reading else { return }
        guard sharing, source?.stream?.isCapturing == true else {
            return stop(L10n.t("공유 준비가 끝난 뒤 앱을 바꿔 주세요.", "Wait until sharing starts before switching apps."))
        }
        reading = true
        guard let next = queued else { return }
        queued = nil
        analysis = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(320))
                try await self?.perform(next)
            } catch {
                guard let self, self.canRead, !Task.isCancelled else { return }
                self.message = error.localizedDescription
                self.announce(self.message)
            }
        }
    }

    func enteredForeground() {
        guard reading else { return }
        // Keep system sharing alive while the user chooses another target. No frame crosses this transition.
        clearAction()
        reading = false
        frame = nil
        displayTime = nil
        analysis?.cancel()
        voice.stopSpeaking(at: .immediate)
        message = L10n.t("공유 중이에요. 새 명령을 준비하거나 중지하세요.", "Still sharing. Queue another command or stop.")
    }

    private func clearAction() {
        if Self.pending === self { Self.pending = nil }
        commandID = nil
        query = ""
        window = nil
    }

    fileprivate func perform(_ command: GuidePolicy.LiveCommand) async throws {
        if command == .stop { stop(); return }
        try Task.checkCancellation()
        if let window, !window.spent, window.opened.duration(to: .now) >= .seconds(8) { clearAction() }
        guard Self.live === self, canRead, commandID == nil, window?.ticket == nil else {
            throw MoveFailure.unavailable
        }
        clearAction()
        let id = UUID()
        commandID = id
        defer { if commandID == id { commandID = nil } }
        let valid: () -> Bool = { [weak self] in
            guard let self else { return false }
            return self.canRead && self.commandID == id && !Task.isCancelled
        }
        switch command {
        case .stop: return
        case let .move(dx, dy):
            guard let pointer, pointer.ready, frame != nil else { throw MoveFailure.unavailable }
            let ok = await pointer.nudge(x: dx, y: dy, whileAllowed: valid)
            guard valid(), ok else { throw MoveFailure.unavailable }
            moves += 1
        case let .find(label):
            let target = try await locate(label, valid: valid)
            guard valid() else { throw MoveFailure.unavailable }
            let direction = GuidePolicy.description(of: target)
            if let pointer {
                let ok = await withCheckedContinuation { result in
                    pointer.point(at: target, size: size, gain: gain, whileAllowed: valid) {
                        result.resume(returning: $0)
                    }
                }
                guard ok, valid() else { throw MoveFailure.unavailable }
                moves += 1
                if allowClick {
                    query = label
                    window = GuidePolicy.ClickWindow(target: target)
                    Self.pending = self
                }
            }
            message = direction
            announce(direction)
        }
    }

    /// Only a user request invokes Vision. Unchanged displays do not necessarily produce new frames.
    private func locate(_ label: String, valid: () -> Bool) async throws -> CGPoint {
        let end = ContinuousClock.now.advanced(by: .seconds(6))
        var checked = -1
        while valid(), ContinuousClock.now < end {
            if let frame, revision != checked, lastChange.duration(to: .now) >= .milliseconds(120) {
                checked = revision
                let result = await Task.detached(priority: .userInitiated) {
                    Self.inspect(frame, for: label)
                }.value
                guard valid() else { throw MoveFailure.unavailable }
                if revision == checked {
                    switch result {
                    case .target(let point): return point
                    case .restricted: throw MoveFailure.restricted
                    case .ambiguous: throw MoveFailure.ambiguous
                    case .missing: break
                    }
                }
            }
            try await Task.sleep(for: .milliseconds(40))
        }
        throw MoveFailure.missing
    }

    private var canRead: Bool {
        reading && running && ContinuousClock.now < deadline && source?.stream?.isCapturing == true
            && UIApplication.shared.isProtectedDataAvailable
            && UIApplication.shared.applicationState == .background
    }

    fileprivate func received(_ pixels: CVPixelBuffer, displayTime: Double?) {
        guard reading else { return }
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

    fileprivate func reserveClick() throws -> UUID {
        guard Self.pending === self, canRead, allowClick, pointer?.ready == true,
              let ticket = window?.reserve() else { throw ClickFailure.unavailable }
        voice.stopSpeaking(at: .immediate)
        return ticket
    }

    fileprivate func cancelClick(_ ticket: UUID, reason: String) {
        if window?.ticket == ticket {
            clearAction()
            message = reason
        }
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
                clearAction()
                clicks += 1
                message = L10n.t("보드가 한 번 클릭했다고 응답했어요.", "The board reported one click.")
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
            else { note = L10n.t("실시간 세션이 만료됐어요.", "The live session expired.") }
            self.stop(note, speak: self.reading)
        }
    }

    func stop(_ note: String = L10n.t("안내를 중단했어요.", "Guidance stopped."), speak: Bool = false) {
        if Self.live === self { Self.live = nil }
        clearAction()
        sharing = false
        queued = nil
        allowClick = false
        window = nil
        displayTime = nil
        running = false
        reading = false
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
        voice.stopSpeaking(at: .immediate)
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

@available(iOS 27.0, *)
private enum MoveFailure: LocalizedError {
    case unavailable, restricted, ambiguous, missing, syntax
    var errorDescription: String? {
        switch self {
        case .unavailable: return L10n.t("공유와 보드 상태를 확인하고 이전 동작이 끝날 때까지 기다리세요.",
                                         "Check sharing and board status. Wait for the previous command to finish.")
        case .restricted: return L10n.t("이 화면에서는 안전하게 이동할 수 없어요.", "Movement blocked on this screen.")
        case .ambiguous: return L10n.t("같은 문구가 여러 개이거나 인식이 불확실해요.", "The label is repeated or unclear.")
        case .missing: return L10n.t("화면에서 찾지 못했어요.", "Couldn’t find the label on screen.")
        case .syntax: return L10n.t("‘왼쪽 24’ 또는 ‘배터리 찾아줘’처럼 말하세요.", "Try “left 24” or “find Battery”.")
        }
    }
}

@available(iOS 27.0, *)
struct SmartusePointerMove: AppIntent {
    static let title: LocalizedStringResource = "실시간 포인터 이동"
    static var supportedModes: IntentModes { .background }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title: "이동 명령") var command: String

    @MainActor
    func perform() async throws -> some IntentResult {
        guard systemContext.currentMode == .background, let session = GuideSession.live else {
            throw MoveFailure.unavailable
        }
        guard let parsed = GuidePolicy.LiveCommand.parse(command) else { throw MoveFailure.syntax }
        try await session.perform(parsed)
        return .result()
    }
}

@available(iOS 27.0, *)
struct SmartusePointerStop: AppIntent {
    static let title: LocalizedStringResource = "실시간 포인터 중지"
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult {
        GuideSession.live?.stop()
        return .result()
    }
}
#endif
