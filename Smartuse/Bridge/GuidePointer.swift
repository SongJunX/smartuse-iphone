#if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
import CoreBluetooth
import UIKit
import Combine

/// A local, one-shot client for the public MuseDive HID board protocol.
/// Only an already-connected accessory can be selected. No scanning or automatic retries.
@available(iOS 27.0, *)
@MainActor final class GuidePointer: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    private static func uuid(_ suffix: String) -> CBUUID {
        CBUUID(string: "6E400001-A9E8-4B1B-9C39-6D6F8A3C" + suffix)
    }

    private let service = uuid("0000"), write = uuid("0001"), reply = uuid("0002"), status = uuid("0003")
    @Published private(set) var note = L10n.t("설정에서 페어링한 보드 한 대만 연결해 주세요.", "Connect one board paired in Settings.")
    @Published private(set) var ready = false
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
        manager = CBCentralManager(delegate: self, queue: .main)
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.disconnect(L10n.t("연결 시간이 지났어요. 보드 상태를 확인해 주세요.", "Connection timed out. Check the board.")) }
        }
    }

    func disconnect(_ reason: String = L10n.t("보드 연결을 해제했어요.", "Board disconnected.")) {
        timeout?.cancel()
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
        guard devices.count == 1, let device = devices.first else {
            return disconnect(L10n.t("호환 보드 한 대만 iPhone에 연결해 주세요.", "Connect exactly one compatible board to your iPhone."))
        }
        board = device
        device.delegate = self
        central.connect(device, options: nil)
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
        peripheral.discoverCharacteristics([write, reply, status], for: found)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === board else { return }
        guard error == nil, let entries = service.characteristics,
              let output = entries.first(where: { $0.uuid == write && $0.properties.contains(.write) }),
              let input = entries.first(where: { $0.uuid == reply && $0.properties.contains(.notify) }) else {
            return disconnect(L10n.t("보드의 통신 방식을 확인해 주세요.", "Check the board’s communication settings."))
        }
        channel = output
        peripheral.setNotifyValue(true, for: input)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor entry: CBCharacteristic, error: Error?) {
        guard peripheral === board, entry.uuid == reply else { return }
        guard error == nil, entry.isNotifying,
              let check = entry.service?.characteristics?.first(where: { $0.uuid == status }) else {
            return disconnect(L10n.t("보드 상태를 확인할 수 없어요.", "Couldn’t check the board’s status."))
        }
        peripheral.readValue(for: check)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor entry: CBCharacteristic, error: Error?) {
        guard peripheral === board else { return }
        guard error == nil, let data = entry.value else { return disconnect(L10n.t("보드 응답을 받지 못했어요.", "No response from the board.")) }
        if entry.uuid == status {
            guard let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  info["hid"] as? String == "ok" else { return disconnect(L10n.t("HID 페어링을 확인해 주세요.",
                                                                                 "Check Bluetooth HID pairing.")) }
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
        guard ready, completion == nil,
              let delta = GuidePolicy.displacement(to: target, size: size, gain: gain) else {
            return finished(false)
        }
        completion = finished
        permit = whileAllowed
        commands = ["reset", "home", "move \(delta.x) \(delta.y) 9"]
        advance()
    }

    /// Only called by an authenticated, confirmed App Intent after rechecking the target.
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
        let id = Int.random(in: 100_000...999_999)
        waitingFor = id
        let packet = Data("\(id) \(commands.removeFirst())".utf8)
        board.writeValue(packet, for: channel, type: .withResponse)
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.disconnect(L10n.t("보드 응답 시간이 지났어요.", "The board didn’t respond in time.")) }
        }
    }
}
#endif
