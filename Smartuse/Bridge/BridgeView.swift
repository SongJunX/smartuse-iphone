import SwiftUI

struct BridgeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showScreenshot = false
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .center, spacing: 14) {
                        Image(systemName: "viewfinder.circle.fill")
                            .font(.system(size: 46)).foregroundStyle(Tone.blue)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.t("다른 앱에서 글자 찾기", "Find text in other apps")).font(.title3.bold())
                            Label(L10n.t("iPhone에서만 처리", "Processed on this iPhone"), systemImage: "lock.fill")
                                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    #if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
                    if #available(iOS 27.0, *),
                       Bundle.main.object(forInfoDictionaryKey: "SmartuseBridgeEnabled") as? String == "YES" {
                        LiveGuideView(query: $query)
                    } else {
                        fallback
                    }
                    #else
                    fallback
                    #endif
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Tone.paper)
            .foregroundStyle(Tone.ink)
            .navigationTitle(L10n.t("화면 가이드", "Screen Guide"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L10n.t("닫기", "Close")) { dismiss() } } }
            .sheet(isPresented: $showScreenshot) { ScreenshotView(initialQuery: query) }
        }
        .tint(Tone.blue)
        .preferredColorScheme(.light)
    }

    private var fallback: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.t("스크린샷으로 찾아보세요", "Find text in a screenshot")).font(.headline)
                Text(L10n.t("찾고 싶은 화면을 캡처한 다음 사진을 선택하세요. 화면 속에서 원하는 글자의 위치를 확인할 수 있어요.",
                            "Take a screenshot, then choose it here to see where the text appears."))
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Button {
                    showScreenshot = true
                } label: {
                    Label(L10n.t("스크린샷 열기", "Open screenshot"), systemImage: "photo")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(.white)
            }
            .guideCard()
            Label(L10n.t("실시간 음성 안내", "Live spoken guidance"), systemImage: "speaker.wave.2").font(.headline)
            Text(L10n.t("실시간 안내는 iOS 27 이상의 실제 iPhone과 해당 기능을 켜서 빌드한 앱에서 쓸 수 있어요. 설정 방법은 저장소의 docs/BRIDGE.ko.md에서 확인하세요.",
                        "Live guidance requires a physical iPhone with iOS 27 or later and a build with live guidance enabled. See docs/BRIDGE.ko.md for setup."))
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension View {
    func guideCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

#if SMARTUSE_LIVE_GUIDE && canImport(ScreenCaptureKit) && !targetEnvironment(simulator) && compiler(>=6.4)
@available(iOS 27.0, *)
private struct LiveGuideView: View {
    @Binding var query: String
    @StateObject private var session = GuideSession()
    @StateObject private var voice = Voice()
    @StateObject private var pointer = GuidePointer()
    @State private var useBoard = false
    @State private var disabledDwell = false
    @State private var manualClick = false
    @State private var gain: CGFloat = 0.78
    @State private var confirm = false
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !session.message.isEmpty {
                HStack(alignment: .top) {
                    if session.running { ProgressView().tint(Tone.blue) }
                    Text(session.message).font(.callout.weight(.medium))
                }
                .guideCard()
            }
            if session.running {
                Text(L10n.t("앱을 전환한 뒤 최대 12초 동안 찾아요. 클릭을 허용했다면 포인터 이동 후 최대 8초 더 공유해요. 공유를 중단하려면 시스템의 화면 공유 표시를 누르거나 Smartuse로 돌아오세요.",
                            "After you switch apps, Smartuse searches for up to 12 seconds. If you allow a click, sharing continues for up to 8 more seconds after the pointer moves. Tap the screen sharing indicator or return to Smartuse to stop."))
                    .font(.subheadline)
                Button(role: .destructive) {
                    session.stop()
                } label: {
                    Label(L10n.t("안내 중단", "Stop guidance"), systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.red).foregroundStyle(.white)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L10n.t("찾을 글자", "Text to find")).font(.headline)
                    HStack {
                        TextField(L10n.t("예시  배터리", "For example, Battery"), text: $query)
                            .textFieldStyle(.roundedBorder).focused($editing)
                            .autocorrectionDisabled().textInputAutocapitalization(.never)
                            .submitLabel(.done).disabled(voice.active)
                        Button {
                            editing = false
                            voice.toggle(update: { query = $0 }, submit: { query = $0 })
                        } label: {
                            Image(systemName: voice.active ? "stop.fill" : "mic.fill")
                                .foregroundStyle(.white).frame(width: 44, height: 44)
                                .background(Tone.blue, in: Circle())
                        }
                        .accessibilityLabel(voice.active ? L10n.t("듣기 완료", "Finish listening") : L10n.t("찾을 글자 말하기", "Speak the text to find"))
                    }
                    if let issue = voice.issue { Text(issue).font(.footnote).foregroundStyle(.secondary) }
                    if !query.isEmpty && !GuidePolicy.accepts(query) {
                        Text(L10n.t("민감한 항목은 제외하고 글자를 포함한 2~48자로 입력하세요.",
                                    "Enter 2–48 characters, including at least one letter. Avoid sensitive terms."))
                            .font(.footnote).foregroundStyle(.red)
                    }
                    Text(L10n.t("공유한 뒤 대상 앱으로 전환하세요. 화면에 같은 문구가 하나만 있으면 그 위치를 음성으로 알려 드려요.",
                                "Start sharing, then switch to the other app. If the text appears exactly once, you’ll hear where it is."))
                        .font(.subheadline)
                }
                .guideCard()
                boardControls
                Button {
                    editing = false
                    confirm = true
                } label: {
                    Label(L10n.t("한 번 안내받기", "Find once"), systemImage: "speaker.wave.2")
                        .frame(maxWidth: .infinity).padding(.vertical, 6).font(.headline)
                }
                .buttonStyle(.borderedProminent).foregroundStyle(.white)
                .disabled(voice.active || !GuidePolicy.accepts(query) || (useBoard && (!pointer.ready || !disabledDwell)))
                Text(L10n.t("화면과 인식한 글자는 저장하거나 서버로 보내지 않아요. 비밀번호, 결제 정보나 개인 메시지가 있는 화면에서는 사용하지 마세요.",
                            "Smartuse doesn’t save or upload the screen or recognized text. Avoid screens with passwords, payment details, or private messages."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .alert(L10n.t("‘\(query)’ 위치를 찾을까요?", "Find “\(query)” on screen?"), isPresented: $confirm) {
            Button(L10n.t("취소", "Cancel"), role: .cancel) {}
            Button(L10n.t("계속", "Continue")) {
                session.start(query: query, pointer: useBoard ? pointer : nil, gain: gain,
                              allowClick: useBoard && manualClick)
                manualClick = false
                disabledDwell = false
            }
        } message: {
            Text(useBoard && manualClick
                 ? L10n.t("선택한 보드에서 클릭을 한 번 허용합니다. 포인터 위치를 확인하고 8초 안에 단축어를 실행해 확인하세요. 민감한 화면에서는 취소하세요.",
                          "This board can click once. Check the pointer, then run and confirm the shortcut within 8 seconds. Cancel if the screen contains sensitive information.")
                 : useBoard
                 ? L10n.t("\(pointer.note) 보드로 포인터만 움직여요. 위치가 부정확할 수 있어요. 다음 창에서 전체 화면 공유를 선택하세요.",
                          "\(pointer.note) will move the pointer only. Its position may be approximate. Choose Share Entire Screen in the next prompt.")
                 : L10n.t("iPhone에서 화면의 글자를 읽어 한 번 안내해요. 다음 창에서 전체 화면 공유를 선택하세요.",
                          "Your iPhone will read the screen and give one spoken hint. Choose Share Entire Screen in the next prompt."))
        }
        .onChange(of: pointer.ready) { _, ready in
            if !ready {
                disabledDwell = false
                manualClick = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            voice.stop()
            session.enteredBackground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            session.enteredForeground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            session.stop()
        }
        .onDisappear {
            voice.stop()
            session.stop()
            pointer.disconnect()
        }
    }

    private var boardControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(L10n.t("ESP32 포인터로 가리키기", "Point with an ESP32"), isOn: $useBoard)
                .font(.headline)
                .onChange(of: useBoard) { _, enabled in
                    if !enabled {
                        pointer.disconnect()
                        manualClick = false
                        disabledDwell = false
                    }
                }
            if useBoard {
                Text(L10n.t("AssistiveTouch와 호환 보드가 필요해요. 기본 설정에서는 포인터만 이동해요.",
                            "Requires AssistiveTouch and a compatible board. By default, the pointer only moves."))
                    .font(.subheadline)
                Label(pointer.note, systemImage: pointer.ready ? "checkmark.circle.fill" : "cursorarrow")
                    .font(.footnote.weight(.medium))
                if pointer.ready {
                    Toggle(L10n.t("자동 클릭과 모서리 동작을 껐습니다",
                                  "I turned off Dwell Control and Hot Corners"), isOn: $disabledDwell).font(.subheadline)
                    Toggle(L10n.t("단축어로 한 번 클릭 허용", "Allow one click via Shortcuts"), isOn: $manualClick).font(.subheadline)
                    if manualClick {
                        Text(L10n.t("동작 버튼에 ‘가리킨 위치 한 번 클릭’ 단축어를 연결하세요. 포인터가 정확한 곳에 있을 때만 버튼을 누르고 확인하세요. 위치가 어긋나면 다른 항목이 눌릴 수 있어요.",
                                    "Assign “Click Once at the Pointer” to the Action button. Press and confirm only when the pointer is on the correct item. A misplaced pointer can click something else."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    DisclosureGroup(L10n.t("포인터 이동 보정", "Calibrate pointer movement")) {
                        Slider(value: $gain, in: 0.40...1.40, step: 0.01)
                        let points = Double(gain).formatted(.number.locale(L10n.locale).precision(.fractionLength(2)))
                        Text(L10n.t("단위당 \(points) pt · 지나치게 멀리 이동하면 수치를 높이세요.",
                                    "\(points) pt per unit. Increase this value if the pointer moves too far."))
                            .font(.caption)
                    }.font(.subheadline)
                } else {
                    Button(L10n.t("연결된 보드 확인", "Check connected board")) { pointer.connect() }
                        .buttonStyle(.bordered)
                }
            } else {
                Text(L10n.t("기본 음성 안내에는 별도 장치가 필요 없어요.",
                            "Spoken guidance works without a board.")).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .guideCard()
    }
}
#endif
