import SwiftUI
import Accessibility

/// Stored in normalized viewport coordinates. Relative motion never needs OCR or a network round trip.
struct PointerPosition: Equatable {
    var x: CGFloat = 0.5
    var y: CGFloat = 0.5
    mutating func move(_ delta: CGSize, over size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        x = min(0.999, max(0.001, x + delta.width / size.width))
        y = min(0.999, max(0.001, y + delta.height / size.height))
    }
    func point(in size: CGSize) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
}

struct SmartCursor: View {
    let position: PointerPosition
    var pressed = false
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Circle().fill(Tone.mint.opacity(pressed ? 0.5 : 0.16))
                    .overlay(Circle().stroke(Tone.mint.opacity(0.75), lineWidth: 1.5))
                    .frame(width: pressed ? 50 : 32, height: pressed ? 50 : 32)
                Image(systemName: "cursorarrow")
                    .font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.85), radius: 1)
                    .shadow(color: .black.opacity(0.44), radius: 3, y: 2)
                    .offset(x: 8, y: 11)
            }.position(position.point(in: proxy.size))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct AppTrackpad: View {
    var dark = false
    var drag: (CGSize) -> Void
    var click: () -> Void
    @State private var previous = CGSize.zero
    @State private var moved = false
    @GestureState private var touching = false
    var body: some View {
        let ink = dark ? Color.white : Tone.blue
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(ink.opacity(dark ? 0.105 : 0.06))
            Canvas { ctx, size in
                for x in stride(from: 12.0, to: size.width - 5, by: 15.0) {
                    for y in stride(from: 12.0, to: size.height - 5, by: 15.0) {
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.7, height: 1.7)), with: .color(ink.opacity(0.19)))
                    }
                }
            }
            VStack(spacing: 6) {
                Image(systemName: "hand.draw.fill").font(.title3)
                Text(L10n.t("밀어서 이동 · 탭해서 클릭", "Slide to move · Tap to click"))
                    .font(.subheadline.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1)
            }.foregroundStyle(ink).opacity(touching ? 0.25 : 1).padding(.horizontal, 10)
        }
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(ink.opacity(touching ? 0.75 : 0.22)))
        .contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, down, _ in down = true }
            .onChanged { event in
                let next = event.translation
                if !moved && hypot(next.width, next.height) < 4 { return }
                moved = true
                drag(CGSize(width: next.width - previous.width, height: next.height - previous.height))
                previous = next
            }
            .onEnded { event in
                if !moved && hypot(event.translation.width, event.translation.height) < 4 { click() }
                moved = false
                previous = .zero
            })
        .onChange(of: touching) { _, down in
            if !down { previous = .zero; moved = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t("트랙패드", "Trackpad"))
        .accessibilityIdentifier("pointer.pad")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { click() }
    }
}

struct PointerLaunchpad: View {
    let demo: () -> Void
    let board: () -> Void
    let web: () -> Void
    @State private var pos = PointerPosition(x: 0.5, y: 0.52)
    private var selected: Int { Int(pos.x * 3) }
    private func activate(_ index: Int) {
        switch index {
        case 0: demo()
        case 1: board()
        default: web()
        }
    }
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(systemName: "cursorarrow.motionlines")
                Text(L10n.t("앱 안에서 조작", "In-app pointer")).font(.headline)
                Spacer()
                Image(systemName: "hand.tap.fill").foregroundStyle(Tone.mint)
            }.foregroundStyle(.white).padding(.horizontal, 4)
            HStack(spacing: 0) {
                target(0, L10n.t("자동 시연", "Auto demo"), "play.fill", "demo")
                target(1, L10n.t("실시간 연결", "Connect"), "computermouse.fill", "guide")
                target(2, L10n.t("웹 작업실", "Web"), "safari.fill", "web")
            }
            .overlay { SmartCursor(position: pos) }
            AppTrackpad(dark: true, drag: { shift in
                pos.move(shift, over: CGSize(width: 200, height: 100))
            }, click: { activate(selected) }).frame(height: 100)
        }.padding(17)
            .background(LinearGradient(colors: [Color(red:0.12,green:0.24,blue:0.83),Tone.blue,
                                                Color(red:0.27,green:0.18,blue:0.78)],
                                       startPoint: .topLeading,endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 28))
    }

    private func target(_ i: Int, _ name: String, _ icon: String, _ id: String) -> some View {
        Button { activate(i) } label: {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 24, weight: .medium))
                Text(name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity, minHeight: 90)
                .foregroundStyle(selected == i ? Tone.ink : Color.white)
                .background(selected == i ? Tone.mint : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 17))
                .padding(.horizontal, 3).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("home." + id)
    }
}

struct SystemPointerSettings: View {
    @Environment(\.scenePhase) private var phase
    @State private var enabled = UIAccessibility.isAssistiveTouchRunning
    @State private var details = false
    @State private var fallback = false
    let connect: () -> Void
    private func settings(devices: Bool) {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            Task { @MainActor in
                do { try await AccessibilitySettings.openSettings(for: devices ? .assistiveTouchDevices : .assistiveTouch) }
                catch { fallback = true }
            }
            return
        }
        #endif
        fallback = true
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.t("다른 앱에서 조작", "Control other apps")).font(.headline)
                Spacer()
                Button { details = true } label: {
                    Label(L10n.t("장비 없이", "No device"), systemImage: "person.crop.circle")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Tone.blue)
                }.accessibilityIdentifier("home.handsfree")
            }
            Button { settings(devices: false) } label: {
                HStack {
                    Image(systemName: "accessibility").font(.title2)
                    Text("AssistiveTouch").font(.headline)
                    Spacer()
                    Text(enabled ? L10n.t("켜짐", "On") : L10n.t("설정 열기", "Open Settings"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(enabled ? Color.green : Tone.blue)
                    Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold))
                }.frame(minHeight: 34).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("home.assistive")
            Divider()
            Button(action: connect) {
                HStack(spacing: 9) {
                    Image(systemName: "cursorarrow.rays").font(.title2)
                    Text(L10n.t("ESP32 실시간 포인터", "ESP32 live pointer")).font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                }.foregroundStyle(Tone.blue).frame(minHeight: 34).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("home.esp32")
            Text(L10n.t("AssistiveTouch를 켜고 마우스나 호환 보드를 연결하세요. Smartuse의 다른 앱 제어에는 ESP32가 필요해요.",
                        "Turn on AssistiveTouch and pair a mouse or board. Smartuse needs an ESP32 to send input to other apps."))
                .font(.footnote).foregroundStyle(Tone.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(17).background(.white, in: RoundedRectangle(cornerRadius: 24))
        .onChange(of: phase) { _, new in if new == .active { enabled = UIAccessibility.isAssistiveTouchRunning } }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.assistiveTouchStatusDidChangeNotification)) { _ in
            enabled = UIAccessibility.isAssistiveTouchRunning
        }
        .alert(L10n.t("손쉬운 사용", "Accessibility"), isPresented: $fallback) {
            Button(L10n.t("확인", "OK")) {}
        } message: { Text(L10n.t("설정 → 손쉬운 사용 → 터치 → AssistiveTouch를 여세요.", "Open Settings → Accessibility → Touch → AssistiveTouch.")) }
        .sheet(isPresented: $details) {
            NavigationStack {
                List {
                    Section(L10n.t("iPhone만 사용할 때 · iOS 26+", "Using just iPhone · iOS 26+")) {
                        Text(L10n.t("설정 → 손쉬운 사용 → 머리 추적을 켜세요.", "Open Settings → Accessibility → Head Tracking and turn it on."))
                        Text(L10n.t("iPhone을 세워 두고 머리를 움직이면 iOS 포인터가 따라갑니다. 원하는 항목에서 멈추면 원이 채워지며 탭합니다.",
                                    "Prop up your iPhone. Move your head to move the iOS pointer, then hold still over an item until the circle fills to tap."))
                        Text(L10n.t("이 포인터는 iOS가 제어합니다. 화면 공유나 Smartuse를 열어 둘 필요가 없어요.",
                                    "iOS controls this pointer. It works even when Smartuse is closed and does not require screen sharing."))
                        Link(L10n.t("Apple 머리 추적 안내", "Apple’s Head Tracking guide"),
                             destination: URL(string: L10n.t("https://support.apple.com/ko-kr/guide/iphone/iph9c3dc17cf/ios","https://support.apple.com/guide/iphone/iph9c3dc17cf/ios"))!)
                    }
                    Section(L10n.t("Bluetooth 마우스 또는 보드", "Bluetooth mouse or board")) {
                        Text(L10n.t("설정 → 손쉬운 사용 → 터치 → AssistiveTouch → 기기에서 연결하세요. 보드로 조작할 때는 잠시 멈춤 제어와 활성 모서리를 꺼 두세요.",
                                    "Pair in Settings → Accessibility → Touch → AssistiveTouch → Devices. Turn off Dwell Control and Hot Corners when using the board."))
                        Button(L10n.t("기기 설정 열기", "Open device settings")) { details = false; settings(devices: true) }
                    }
                }
                .navigationTitle(L10n.t("포인터 설정", "Pointer setup")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(L10n.t("완료", "Done")) { details = false } }
            }
        }
    }
}

struct PointerDemo: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var driver: Browser

    @MainActor init(prepared: Browser? = nil) {
        _driver = StateObject(wrappedValue: prepared ?? Browser(url: nil, initial: "", sandboxDemo: true))
    }

    private func stop() { driver.abort(L10n.t("직접 움직여 보세요.", "Move the pointer yourself.")) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { stop(); dismiss() } label: { Image(systemName: "xmark").frame(width: 40, height: 44) }
                    .accessibilityLabel(L10n.t("닫기", "Close"))
                Spacer()
                Text(L10n.t("포인터 자동 시연", "Pointer demo")).font(.headline)
                Spacer()
                Button { driver.showDemo() } label: { Image(systemName: "arrow.counterclockwise").frame(width: 40, height: 44) }
                    .accessibilityLabel(L10n.t("다시 실행", "Replay")).disabled(driver.loading)
            }.padding(.horizontal, 10).padding(.vertical, 5)
            BrowserSurface(web: driver.web)
                .allowsHitTesting(!driver.busy && !driver.loading)
                .overlay {
                    if driver.loading {
                        ProgressView(L10n.t("연습 화면을 여는 중…", "Opening the offline page…"))
                            .padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .overlay { SmartCursor(position: driver.cursor, pressed: driver.pressing) }
                .clipped()
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: driver.completed ? "checkmark.circle.fill" : "cursorarrow.motionlines")
                        .foregroundStyle(driver.completed ? Color.green : Tone.blue)
                    Text(driver.loading ? L10n.t("시연 준비 중", "Loading demo…") : driver.status).font(.subheadline.weight(.medium)).lineLimit(2)
                        .accessibilityIdentifier("demo.status")
                    Spacer()
                    if driver.busy {
                        Button(L10n.t("중지", "Stop")) { stop() }.foregroundStyle(.red).accessibilityIdentifier("demo.stop")
                    } else {
                        Button(L10n.t("다시 실행", "Replay")) { driver.showDemo() }.disabled(driver.loading)
                            .foregroundStyle(Tone.blue).accessibilityIdentifier("demo.replay")
                    }
                }.frame(minHeight: 37)
                AppTrackpad(drag: { delta in
                    if driver.busy { stop() }
                    driver.movePointer(delta)
                }, click: {
                    if driver.busy { stop() }
                    else { driver.clickPointer() }
                }).frame(height: 108)
            }.padding(15)
        }.background(Tone.paper).foregroundStyle(Tone.ink)
        .task {
            await Task.yield()
            if !Task.isCancelled { driver.showDemo() }
        }
        .onDisappear { driver.hideDemo() }
        .onChange(of: phase) { _, next in if next != .active { driver.hideDemo(); stop() } }
    }
}
