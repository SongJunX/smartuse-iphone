import SwiftUI

struct BridgeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var demo = false
    @State private var screenshot = false

    var body: some View {
        NavigationStack {
            Group {
                #if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
                if #available(iOS 27.0, *),
                   Bundle.main.object(forInfoDictionaryKey: "SmartuseBridgeEnabled") as? String == "YES" {
                    LiveGuideView(showDemo: { demo = true })
                } else {
                    fallback
                }
                #else
                fallback
                #endif
            }
            .background(Tone.paper)
            .foregroundStyle(Tone.ink)
            .navigationTitle(L10n.t("실시간 포인터", "Live Pointer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.t("닫기", "Close")) { dismiss() }
                }
            }
            .sheet(isPresented: $screenshot) { ScreenshotView(initialQuery: "") }
            .fullScreenCover(isPresented: $demo) { PointerDemo() }
        }
        .tint(Tone.blue)
        .preferredColorScheme(.light)
    }

    private var fallback: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                DemoEntry { demo = true }
                VStack(alignment: .leading, spacing: 12) {
                    Label(L10n.t("다른 앱에서 사용하기", "Use in other apps"), systemImage: "iphone")
                        .font(.headline)
                    Text(L10n.t("실시간 제어에는 iOS 27 이상 실제 iPhone, 해당 기능이 포함된 빌드와 호환 ESP32가 필요해요. 지금은 스크린샷의 글자를 찾아볼 수 있어요.",
                                "Live control needs a physical iPhone with iOS 27 or later, a live-enabled build and a compatible ESP32. You can find text in screenshots here."))
                        .font(.subheadline)
                    Button {
                        screenshot = true
                    } label: {
                        Label(L10n.t("스크린샷 열기", "Open screenshot"), systemImage: "photo")
                    }.buttonStyle(.bordered)
                }.guideCard()
            }.padding(20)
        }
    }
}

private struct DemoEntry: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "cursorarrow.rays").font(.system(size: 25, weight: .medium))
                    .frame(width: 46, height: 46).background(.white.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("바로 움직여 보기", "Try the pointer")).font(.headline)
                    Text(L10n.t("앱 안에서 연습 · 보드 없이", "In-app practice · No board needed"))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.88))
                }
                Spacer(minLength: 2)
                Image(systemName: "arrow.up.right").font(.headline)
            }
            .foregroundStyle(.white).padding(18)
            .background(LinearGradient(colors: [Tone.blue, .indigo], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(.plain).accessibilityIdentifier("pointer.practice")
    }
}

private extension View {
    func guideCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(17)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

#if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
import CoreBluetooth

@available(iOS 27.0, *)
private struct LiveGuideView: View {
    let showDemo: () -> Void
    @StateObject private var session = GuideSession()
    @StateObject private var voice = Voice()
    @StateObject private var pointer = GuidePointer()
    @State private var query = ""
    @State private var disabledDwell = false
    @State private var manualClick = false
    @State private var gain: CGFloat = 0.78
    @State private var confirm = false
    @FocusState private var editing: Bool

    var body: some View {
        Group {
            if pointer.tracking {
                trackpad
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if !session.running {
                            DemoEntry {
                                stopAll()
                                showDemo()
                            }
                            boardControls
                        }
                        shareControls
                        shortcuts
                    }.padding(18)
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .interactiveDismissDisabled(pointer.tracking || session.running)
        .alert(L10n.t("전체 화면을 공유할까요?", "Share the entire screen?"), isPresented: $confirm) {
            Button(L10n.t("취소", "Cancel"), role: .cancel) {}
            Button(L10n.t("계속", "Continue")) {
                session.start(query: query, pointer: pointer.ready ? pointer : nil,
                              gain: gain, allowClick: pointer.ready && disabledDwell && manualClick)
                query = ""
            }
        } message: {
            Text(L10n.t("최대 5분간 공유하며 다른 앱에서 단축어 명령을 받을 수 있어요. 민감한 화면은 피하세요. 공유 표시를 누르거나 Smartuse에서 중지하세요.",
                        "For up to 5 minutes, Smartuse can receive shortcut commands while you use other apps. Avoid sensitive screens. Stop via the sharing indicator or Smartuse."))
        }
        .onChange(of: pointer.ready) { wasReady, ready in
            if wasReady && !ready {
                disabledDwell = false
                manualClick = false
                if session.running { session.stop(L10n.t("보드 연결이 끊겼어요.", "Board disconnected.")) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            if pointer.tracking { pointer.disconnect() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            voice.stop()
            session.enteredBackground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            session.enteredForeground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            stopAll()
        }
        .onDisappear { stopAll() }
    }

    private func stopAll() {
        voice.stop()
        if session.running { session.stop() }
        if pointer.ready || pointer.scanning || pointer.tracking { pointer.disconnect() }
        manualClick = false
        disabledDwell = false
    }

    private var boardControls: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(L10n.t("AssistiveTouch 마우스", "AssistiveTouch mouse"), systemImage: "computermouse")
                .font(.headline)
            if !pointer.ready {
                Text(L10n.t("AssistiveTouch를 켜고 호환 ESP32 보드를 준비하세요. 신뢰하는 기기만 페어링하세요.",
                            "Turn on AssistiveTouch and power your compatible ESP32. Pair only a board you trust."))
                    .font(.subheadline)
            }
            Label(pointer.note, systemImage: pointer.ready ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right")
                .font(.footnote.weight(.medium)).foregroundStyle(Tone.muted)
            if pointer.ready {
                Toggle(L10n.t("자동 클릭과 모서리 동작을 껐습니다", "I turned off Dwell Control and Hot Corners"),
                       isOn: $disabledDwell).font(.subheadline)
                Toggle(L10n.t("직접 클릭 허용", "Allow manual clicks"), isOn: $manualClick)
                    .font(.subheadline)
                if manualClick {
                    Text(L10n.t("패드에서 이동 후 직접 탭하면 바로 클릭돼요. 다른 앱에서는 글자를 찾은 후 단축어 확인이 필요해요.",
                                "Tap the pad after moving to click immediately. In other apps, find a label and confirm with Shortcuts."))
                        .font(.footnote).foregroundStyle(Tone.muted)
                }
                DisclosureGroup(L10n.t("포인터 이동 보정", "Calibrate movement")) {
                    Slider(value: $gain, in: 0.40...1.40, step: 0.01)
                    let points = Double(gain).formatted(.number.locale(L10n.locale).precision(.fractionLength(2)))
                    Text(L10n.t("단위당 \(points) pt · 너무 멀리 이동하면 값을 높이세요.",
                                "\(points) pt per unit. Increase if the pointer overshoots.")).font(.caption)
                }.font(.subheadline)
                Button {
                    editing = false
                    voice.stop()
                    pointer.startPad(gain: gain, clicksAllowed: manualClick)
                } label: {
                    Label(L10n.t("트랙패드 시작", "Start trackpad"), systemImage: "hand.draw.fill")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.borderedProminent).foregroundStyle(.white).disabled(!disabledDwell)
                Button(L10n.t("보드 연결 해제", "Disconnect board")) { pointer.disconnect() }
                    .font(.subheadline)
            } else {
                ForEach(pointer.choices, id: \.identifier) { board in
                    Button("\(board.name ?? "ESP32") · \(board.identifier.uuidString.prefix(6))") { pointer.select(board) }
                }
                Button {
                    if pointer.scanning { pointer.disconnect() } else { pointer.connect() }
                } label: {
                    Label(pointer.scanning ? L10n.t("취소", "Cancel") : L10n.t("보드 연결", "Connect board"),
                          systemImage: pointer.scanning ? "xmark" : "link")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.borderedProminent).foregroundStyle(.white)
            }
        }.guideCard()
    }

    private var trackpad: some View {
        VStack(spacing: 14) {
            Label(L10n.t("트랙패드 사용 중", "Trackpad active"), systemImage: "computermouse.fill")
                .font(.headline)
            Text(pointer.note).font(.caption).foregroundStyle(Tone.muted)
            ZStack {
                RoundedRectangle(cornerRadius: 26).fill(.white)
                Canvas { context, size in
                    for x in stride(from: 18.0, to: size.width - 10, by: 18) {
                        for y in stride(from: 18.0, to: size.height - 10, by: 18) {
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)),
                                         with: .color(Tone.blue.opacity(0.15)))
                        }
                    }
                }
                Image(systemName: "hand.draw").font(.system(size: 60)).foregroundStyle(Tone.blue.opacity(0.30))
                BoardFingerSurface(drag: pointer.drag, tap: pointer.tapPad)
            }
            .contentShape(Rectangle())
            .accessibilityLabel(L10n.t("물리 마우스 트랙패드", "Hardware mouse trackpad"))
            HStack {
                Text(pointer.measuredMS.map { "BLE \($0) ms" } ?? "BLE —")
                Spacer()
                Text(L10n.t("클릭 \(pointer.clicks)회", "\(pointer.clicks) clicks"))
            }.font(.subheadline.monospacedDigit()).foregroundStyle(Tone.muted)
            Text(manualClick
                 ? L10n.t("한 손가락으로 밀고, 위치가 맞으면 5초 내에 패드를 탭해 클릭하세요.",
                          "Slide one finger. If the pointer is on the right item, tap the pad within 5 seconds to click.")
                 : L10n.t("한 손가락으로 밀어 움직이세요. 클릭은 꺼져 있어요.",
                          "Slide one finger to move. Clicks are off."))
                .font(.subheadline)
            stopButton
        }.padding(20)
    }

    private var stopButton: some View {
        Button(role: .destructive, action: stopAll) {
            Label(L10n.t("중지", "Stop"), systemImage: "stop.fill")
                .frame(maxWidth: .infinity).padding(.vertical, 7)
        }.buttonStyle(.borderedProminent).tint(.red).foregroundStyle(.white)
    }

    private var shareControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(session.sharing ? L10n.t("실시간 공유 중", "Live sharing active") : L10n.t("다른 앱에서 사용", "Use in other apps"),
                  systemImage: "rectangle.on.rectangle").font(.headline)
            if !session.message.isEmpty { Text(session.message).font(.subheadline.weight(.medium)) }
            if session.running {
                Text(L10n.t("이동 \(session.moves)회 · 클릭 \(session.clicks)회",
                            "\(session.moves) moves · \(session.clicks) clicks")).font(.footnote.monospacedDigit())
                stopButton
            }
            if !session.running || session.sharing {
                Text(pointer.ready
                     ? L10n.t("앱을 전환한 뒤 단축어로 이동하거나 글자를 찾으세요. 돌아와서 다음 명령을 준비할 수도 있어요.",
                              "Switch apps and use Shortcuts to move or find a label. You can also return here to queue the next command.")
                     : L10n.t("보드 없이 글자 위치를 음성으로 안내받을 수 있어요.",
                              "Without a board, you can hear where a label appears."))
                    .font(.subheadline)
                HStack {
                    TextField(session.sharing ? L10n.t("배터리 또는 왼쪽 24", "Battery or left 24") :
                                L10n.t("처음 찾을 글자 (선택)", "First label (optional)"), text: $query)
                        .textFieldStyle(.roundedBorder).focused($editing)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    if !session.running {
                        Button {
                            editing = false
                            voice.toggle(update: { query = $0 }, submit: { query = $0 })
                        } label: {
                            Image(systemName: voice.active ? "stop.fill" : "mic.fill")
                                .foregroundStyle(.white).frame(width: 42, height: 42).background(Tone.blue, in: Circle())
                        }.accessibilityLabel(L10n.t("찾을 글자 말하기", "Speak the label"))
                    }
                }
                if let issue = voice.issue { Text(issue).font(.footnote).foregroundStyle(Tone.muted) }
                if session.sharing {
                    Button(L10n.t("다음 앱 전환 시 실행", "Run on next app switch")) {
                        editing = false
                        session.queue(query)
                        query = ""
                    }.buttonStyle(.bordered).disabled(query.isEmpty)
                } else {
                    Button {
                        editing = false
                        confirm = true
                    } label: {
                        Label(L10n.t("실시간 공유 시작", "Start live sharing"), systemImage: "dot.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity).padding(.vertical, 5)
                    }.buttonStyle(.borderedProminent).foregroundStyle(.white)
                        .disabled(voice.active || pointer.scanning || (pointer.ready && !disabledDwell)
                                  || (!query.isEmpty && !GuidePolicy.accepts(query)))
                }
                Text(L10n.t("화면과 글자는 기기에서만 처리해요. 비밀번호, 결제, 개인 대화 화면에서는 중지하세요.",
                            "Screen and text stay on your iPhone. Stop before passwords, payments or private chats."))
                    .font(.footnote).foregroundStyle(Tone.muted)
            }
        }.guideCard()
    }

    private var shortcuts: some View {
        DisclosureGroup(L10n.t("단축어로 제어하기", "Control with Shortcuts")) {
            Text(L10n.t("단축어에서 ‘텍스트 받아쓰기’의 결과를 ‘실시간 포인터 이동’에 연결하세요. ‘왼쪽 24’, ‘아래’, ‘배터리 찾아줘’처럼 말하세요. 클릭은 ‘가리킨 위치 한 번 클릭’으로 직접 확인하고, 종료하려면 ‘실시간 포인터 중지’를 사용하세요.",
                        "In Shortcuts, pass Dictate Text to Move Live Pointer. Try “left 24”, “down” or “find Battery”. After finding a label, use Click Once at the Pointer to confirm a click. Use Stop Live Pointer to finish."))
                .font(.subheadline).padding(.top, 10)
        }.guideCard()
    }
}

/// Ignore pointer-generated touches so a board click can never synthesize another pad click.
private struct BoardFingerSurface: UIViewRepresentable {
    let drag: (CGSize) -> Void
    let tap: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator
        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.move(_:)))
        pan.maximumNumberOfTouches = 1
        let click = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.click))
        for gesture in [pan, click] {
            gesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            view.addGestureRecognizer(gesture)
        }
        click.require(toFail: pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.owner = self }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject {
        var owner: BoardFingerSurface
        init(_ owner: BoardFingerSurface) { self.owner = owner }
        @objc func move(_ pan: UIPanGestureRecognizer) {
            guard let view = pan.view, pan.state == .changed || pan.state == .began || pan.state == .ended else { return }
            let delta = pan.translation(in: view)
            pan.setTranslation(.zero, in: view)
            owner.drag(CGSize(width: delta.x, height: delta.y))
        }
        @objc func click() { owner.tap() }
    }
}
#endif
