#if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
import CoreBluetooth
import UIKit
import Combine

/// Local client for the public MuseDive HID protocol. One outstanding command, no retries.
/// Scanning is user-triggered. New peripherals need explicit selection before pairing.
@available(iOS 27.0, *)
@MainActor final class GuidePointer: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    private static func uuid(_ suffix: String) -> CBUUID {
        CBUUID(string: "6E400001-A9E8-4B1B-9C39-6D6F8A3C" + suffix)
    }

    private let service = uuid("0000"), write = uuid("0001"), reply = uuid("0002"), status = uuid("0003")
    @Published private(set) var note = L10n.t("설정에서 페어링한 보드 한 대만 연결해 주세요.", "Connect one board paired in Settings.")
    @Published private(set) var ready = false
    @Published private(set) var scanning = false
    @Published private(set) var choices: [CBPeripheral] = []
    @Published private(set) var tracking = false
    @Published private(set) var measuredMS: Int?
    @Published private(set) var clicks = 0
    private let pairing = uuid("0005")
    private var handshaking = false
    private var authenticated = false
    private var motion = GuidePolicy.MotionBuffer()
    private var lastMove: ContinuousClock.Instant?
    private var padGain: CGFloat = 0.78
    private var padClicks = false
    private var padDeadline: ContinuousClock.Instant = .now
    private var padLimit: Task<Void, Never>?
    private var requestID = Int.random(in: 100_000...900_000)
    private var manager: CBCentralManager?
    private var board: CBPeripheral?
    private var channel: CBCharacteristic?
    private var timeout: Task<Void, Never>?
    private var commands: [String] = []
    private var waitingFor: Int?
    private var permit: (() -> Bool)?
    private var completion: ((Bool) -> Void)?

    func connect() {
        disconnect()
        guard UIAccessibility.isAssistiveTouchRunning else {
            note = L10n.t("손쉬운 사용에서 AssistiveTouch를 켜 주세요.", "Turn on AssistiveTouch in Accessibility settings.")
            return
        }
        note = L10n.t("연결된 보드를 확인 중이에요.", "Checking the connected board…")
        scanning = true
        manager = CBCentralManager(delegate: self, queue: .main)
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { self?.disconnect(L10n.t("연결 시간이 지났어요. 보드 상태를 확인해 주세요.", "Connection timed out. Check the board.")) }
        }
    }

    func disconnect(_ reason: String = L10n.t("보드 연결을 해제했어요.", "Board disconnected.")) {
        timeout?.cancel()
        padLimit?.cancel()
        tracking = false
        padClicks = false
        motion = .init()
        lastMove = nil
        scanning = false
        choices.removeAll()
        handshaking = false
        authenticated = false
        if manager?.state == .poweredOn { manager?.stopScan() }
        manager?.delegate = nil
        board?.delegate = nil
        if let board { manager?.cancelPeripheralConnection(board) }
        board = nil
        manager = nil
        channel = nil
        ready = false
        commands.removeAll()
        permit = nil
        waitingFor = nil
        note = reason
        let finish = completion
        completion = nil
        finish?(false)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central === manager else { return }
        if central.state == .unknown || central.state == .resetting { return }
        guard central.state == .poweredOn else { return disconnect(L10n.t("Bluetooth 설정과 권한을 확인해 주세요.",
                                                                          "Check your Bluetooth settings and permissions.")) }
        let devices = central.retrieveConnectedPeripherals(withServices: [service])
        if devices.count == 1, let only = devices.first {
            choices = devices
            select(only)
        } else {
            choices = devices
            note = L10n.t("직접 관리하는 보드만 선택하세요.", "Choose only a board you control.")
            central.scanForPeripherals(withServices: [service])
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard central === manager, scanning, board == nil,
              !choices.contains(where: { $0.identifier == peripheral.identifier }) else { return }
        choices.append(peripheral)
    }

    func select(_ device: CBPeripheral) {
        guard scanning, board == nil, let manager, choices.contains(where: { $0 === device }) else { return }
        manager.stopScan()
        choices.removeAll()
        note = L10n.t("보드와 연결 중이에요. 페어링을 확인하세요.", "Connecting. Check the Bluetooth pairing prompt.")
        board = device
        device.delegate = self
        manager.connect(device)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard central === manager, board === peripheral else { return }
        peripheral.discoverServices([service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if central === manager { disconnect(L10n.t("보드와 연결하지 못했어요.", "Couldn’t connect to the board.")) }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if central === manager { disconnect(L10n.t("보드 연결이 끊겼어요.", "Lost connection to the board.")) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === board else { return }
        guard error == nil, let found = peripheral.services?.first(where: { $0.uuid == service }) else {
            return disconnect(L10n.t("호환 서비스를 찾지 못했어요.", "No compatible Bluetooth service found."))
        }
        peripheral.discoverCharacteristics([write, reply, status, pairing], for: found)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === board else { return }
        guard error == nil, let entries = service.characteristics,
              let output = entries.first(where: { $0.uuid == write && $0.properties.contains(.write) }),
              let report = entries.first(where: { $0.uuid == status && $0.properties.contains(.notify) }),
              let input = entries.first(where: { $0.uuid == reply && $0.properties.contains(.notify) }) else {
            return disconnect(L10n.t("보드의 통신 방식을 확인해 주세요.", "Check the board’s communication settings."))
        }
        channel = output
        peripheral.setNotifyValue(true, for: input)
        peripheral.setNotifyValue(true, for: report)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor entry: CBCharacteristic, error: Error?) {
        guard peripheral === board else { return }
        guard error == nil, entry.isNotifying, let entries = entry.service?.characteristics else {
            return disconnect(L10n.t("보드 알림을 켤 수 없어요.", "Couldn’t subscribe to board notifications."))
        }
        guard !handshaking, entries.first(where: { $0.uuid == reply })?.isNotifying == true,
              entries.first(where: { $0.uuid == status })?.isNotifying == true,
              let secure = entries.first(where: { $0.uuid == pairing }) else { return }
        handshaking = true
        // Encrypted GATT read delegates the normal pairing flow to iOS.
        peripheral.readValue(for: secure)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor entry: CBCharacteristic, error: Error?) {
        guard peripheral === board else { return }
        guard error == nil, let data = entry.value else { return disconnect(L10n.t("보드 응답을 받지 못했어요.", "No response from the board.")) }
        if entry.uuid == pairing {
            authenticated = true
            if let report = entry.service?.characteristics?.first(where: { $0.uuid == status }) {
                peripheral.readValue(for: report)
            }
        } else if entry.uuid == status {
            guard authenticated else { return }
            guard let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  info["hid"] as? String == "ok" else {
                if ready { disconnect(L10n.t("HID 연결이 끊겼어요.", "HID disconnected.")) }
                else { note = L10n.t("설정에서 HID 연결을 확인하세요.", "Check the HID connection in Settings.") }
                return
            }
            guard !ready else { return }
            scanning = false
            timeout?.cancel()
            note = "\(peripheral.name ?? "ESP32") · \(peripheral.identifier.uuidString.prefix(6))"
            ready = true
        } else if entry.uuid == reply, let id = waitingFor,
                  let reply = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  reply.hasPrefix("\(id) ") {
            guard reply == "\(id) ok" else { return disconnect(L10n.t("보드에서 요청을 거절했어요.", "The board rejected the request.")) }
            waitingFor = nil
            advance()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor entry: CBCharacteristic, error: Error?) {
        if peripheral === board, error != nil { disconnect(L10n.t("포인터 이동 요청을 전달하지 못했어요.", "Couldn’t send the pointer command.")) }
    }

    func point(at target: CGPoint, size: CGSize, gain: CGFloat,
               whileAllowed: @escaping () -> Bool, finished: @escaping (Bool) -> Void) {
        let bottom = target.y > 0.5
        let local = CGPoint(x: target.x, y: bottom ? 1 - target.y : target.y)
        guard ready, !tracking, completion == nil,
              let delta = GuidePolicy.displacement(to: local, size: size, gain: gain) else {
            return finished(false)
        }
        completion = finished
        permit = whileAllowed
        commands = ["reset", bottom ? "home down" : "home", "move \(delta.x) \(bottom ? -delta.y : delta.y) 9"]
        advance()
    }

    func nudge(x: Int, y: Int, whileAllowed: @escaping () -> Bool) async -> Bool {
        guard ready, !tracking, completion == nil, (-240...240).contains(x), (-240...240).contains(y) else { return false }
        return await withCheckedContinuation { result in
            completion = { result.resume(returning: $0) }
            permit = whileAllowed
            commands = ["move \(x) \(y) 16"]
            advance()
        }
    }

    // The foreground pad has no screen-capture dependency. Only physical finger gestures enter here.
    func startPad(gain: CGFloat, clicksAllowed: Bool) {
        guard ready, !tracking, completion == nil, UIApplication.shared.applicationState == .active else { return }
        padGain = gain
        padClicks = clicksAllowed
        measuredMS = nil
        clicks = 0
        lastMove = nil
        motion = .init()
        tracking = true
        padDeadline = ContinuousClock.now.advanced(by: .seconds(300))
        padLimit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(300))
            if !Task.isCancelled { self?.disconnect() }
        }
    }

    private var canTrack: Bool {
        tracking && ready && ContinuousClock.now < padDeadline
            && UIApplication.shared.applicationState == .active && UIApplication.shared.isProtectedDataAvailable
    }

    func drag(_ delta: CGSize) {
        guard canTrack else { return }
        motion.add(delta, gain: padGain)
        pump()
    }

    private func pump() {
        guard canTrack, completion == nil, let step = motion.take() else { return }
        let sent = ContinuousClock.now
        completion = { [weak self] ok in
            guard let self, ok, self.canTrack else { return }
            self.lastMove = .now
            let duration = sent.duration(to: .now).components
            self.measuredMS = Int(duration.seconds * 1000 + duration.attoseconds / 1_000_000_000_000_000)
            self.pump()
        }
        permit = { [weak self] in self?.canTrack == true }
        commands = ["move \(step.x) \(step.y) 24"]
        advance()
    }

    /// A deliberate finger tap consumes a recent acknowledged move. Never replay or queue a click.
    func tapPad() {
        guard canTrack, padClicks, completion == nil, let lastMove,
              lastMove.duration(to: .now) < .seconds(5) else { return }
        self.lastMove = nil
        motion = .init()
        completion = { [weak self] ok in
            guard let self, self.canTrack, ok else { return }
            self.clicks += 1
            self.motion = .init()
        }
        permit = { [weak self] in self?.canTrack == true }
        commands = ["click"]
        advance()
    }

    /// External clicks require an authenticated, confirmed App Intent and rechecked target.
    func clickOnce(whileAllowed: @escaping () -> Bool) async -> Bool {
        guard ready, completion == nil else { return false }
        return await withCheckedContinuation { result in
            completion = { result.resume(returning: $0) }
            permit = whileAllowed
            commands = ["click"]
            advance()
        }
    }

    private func advance() {
        timeout?.cancel()
        // A click can change the screen before its acknowledgement arrives.
        // Validate before every write, never require the old screen after the final write.
        if commands.isEmpty {
            let finish = completion
            completion = nil
            permit = nil
            finish?(true)
            return
        }
        guard let board, let channel, ready, UIAccessibility.isAssistiveTouchRunning,
              permit?() == true else { return disconnect() }
        requestID = requestID >= 999_999_999 ? 1 : requestID + 1
        let id = requestID
        waitingFor = id
        let packet = Data("\(id) \(commands.removeFirst())".utf8)
        // Keep the protocol-level acknowledgement even when the faster GATT path is available.
        let fast = tracking && channel.properties.contains(.writeWithoutResponse)
            && board.canSendWriteWithoutResponse && packet.count <= board.maximumWriteValueLength(for: .withoutResponse)
        board.writeValue(packet, for: channel, type: fast ? .withoutResponse : .withResponse)
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.disconnect(L10n.t("보드 응답 시간이 지났어요.", "The board didn’t respond in time.")) }
        }
    }
}
#endif
