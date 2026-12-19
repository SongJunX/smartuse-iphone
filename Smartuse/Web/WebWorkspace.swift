import SwiftUI
import WebKit

struct WebWorkspace: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var planner: Planner
    @StateObject private var driver: Browser
    @StateObject private var voice = Voice()
    @State private var text = ""
    @State private var mode: PlanningMode = .local
    @State private var settings = false
    @State private var editURL = false
    @State private var trackpad = false
    @State private var address = ""
    @State private var addressError = false

    init(url: URL?, initial: String) {
        _driver = StateObject(wrappedValue: Browser(url: url, initial: initial))
    }

    private func run(_ value: String) {
        voice.stop()
        voice.issue = nil
        driver.run(value, mode: mode)
        text = ""
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 36, height: 44)
                }.accessibilityLabel(L10n.t("닫기", "Close"))
                Button {
                    address = driver.address
                    editURL = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: driver.address.isEmpty ? "globe" : "lock.fill").font(.footnote)
                        Text(driver.domain).lineLimit(1).font(.subheadline.weight(.semibold))
                        Image(systemName: "pencil").font(.caption)
                    }.frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(.white, in: Capsule())
                }.accessibilityLabel(L10n.t("주소 변경", "Change address"))
                Button { trackpad.toggle() } label: {
                    Image(systemName: trackpad ? "computermouse.fill" : "computermouse")
                        .frame(width: 38, height: 44).foregroundStyle(trackpad ? Tone.blue : Tone.muted)
                }.accessibilityLabel(L10n.t("트랙패드", "Trackpad")).accessibilityIdentifier("web.pad")
                Menu {
                    Button(L10n.t("연습 페이지", "Practice page"), systemImage: "sparkles") { driver.practice() }
                    Button(L10n.t("이전 페이지", "Previous page"), systemImage: "chevron.left") { driver.run(L10n.t("뒤로", "Go back"), mode: .local) }
                    Button(L10n.t("새로 고침", "Reload"), systemImage: "arrow.clockwise") { driver.web.reload() }
                    Button(L10n.t("AI 연결 설정", "AI connection settings"), systemImage: "gearshape") { settings = true }
                } label: { Image(systemName: "ellipsis").frame(width: 36, height: 44) }
                .accessibilityLabel(L10n.t("추가 작업", "More actions"))
            }.padding(.horizontal, 10).padding(.vertical, 10).foregroundStyle(Tone.ink)
            BrowserSurface(web: driver.web)
                .overlay { SmartCursor(position: driver.cursor, pressed: driver.pressing) }
                .allowsHitTesting(driver.approval == nil && driver.disclosure == nil && !driver.busy)
                .privacySensitive()
                .overlay {
                    if driver.loading {
                        ProgressView(L10n.t("페이지를 여는 중…", "Opening page…")).padding(24).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            Divider()
            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    if driver.busy || voice.active {
                        Button(L10n.t("중지", "Stop")) {
                            driver.abort(L10n.t("중지했어요.", "Stopped."))
                            voice.stop()
                        }.font(.subheadline.bold()).foregroundStyle(.red)
                    } else {
                        Menu {
                            Button(L10n.t("기본 명령", "Local commands"), systemImage: "iphone") { mode = .local }
                            Button("Apple Intelligence", systemImage: "apple.intelligence") { mode = .device }
                                .disabled(!OnDevice.available)
                            if planner.ready {
                                Button(L10n.t("AI 서버", "AI server"), systemImage: "network") { mode = .server }
                            }
                            Button(L10n.t("AI 연결 설정", "AI connection settings"), systemImage: "gearshape") { settings = true }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: mode == .local ? "iphone" : "sparkles")
                                Text(mode == .local ? L10n.t("기기", "Local") : (mode == .device ? L10n.t("기기 AI", "Local AI") : L10n.t("서버 AI", "Server AI")))
                                Image(systemName: "chevron.down").font(.caption2)
                            }.font(.caption.bold()).padding(.vertical, 7).padding(.horizontal, 10)
                                .background(Tone.blue.opacity(0.1), in: Capsule())
                        }.accessibilityLabel(L10n.t("AI 모드 전환", "Choose a mode"))
                    }
                    Text(voice.issue ?? driver.status).font(.footnote.weight(.medium))
                        .foregroundStyle(Tone.muted).lineLimit(4).accessibilityIdentifier("status")
                    Spacer(minLength: 0)
                }
                if trackpad {
                    AppTrackpad(drag: driver.movePointer, click: driver.clickPointer).frame(height: 110)
                } else if driver.address.isEmpty && mode == .local {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach([L10n.t("강릉 찾아줘", "Find Gangneung"), L10n.t("강릉 눌러줘", "Tap Gangneung"), L10n.t("목록 눌러줘", "Tap List"), L10n.t("제주 입력해 줘", "Type Jeju"), L10n.t("아래로", "Scroll down")], id: \.self) { instruction in
                                Button {
                                    run(instruction)
                                } label: {
                                    Text(instruction).font(.footnote.weight(.medium))
                                        .padding(.horizontal, 13).frame(minHeight: 40)
                                        .foregroundStyle(Tone.blue).background(.white, in: Capsule())
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                    }.disabled(driver.busy || driver.loading)
                } else if mode != .local && !driver.lastGoal.isEmpty {
                    Button(L10n.t("같은 목표로 다음 단계 요청", "Suggest the next step")) { run(driver.lastGoal) }
                        .font(.footnote.bold()).disabled(driver.busy || driver.loading)
                }
                CommandBar(text: $text, placeholder: L10n.t("이 화면에 명령하기", "Command for this page"), submit: { run(text) },
                           listening: voice.active, mic: {
                    voice.toggle(update: { text = $0 }, submit: run)
                }).disabled(driver.busy || driver.loading)
            }.padding(14)
        }
        .background(Tone.paper)
        .onDisappear { driver.abort(); voice.stop(); driver.web.stopLoading() }
        .onChange(of: phase) { _, state in
            if state != .active { driver.abort(L10n.t("돌아오면 다시 요청해 주세요.", "Request the action again when you return.")) }
            if state == .background { voice.stop() }
        }
        .onChange(of: settings) { _, show in
            if show { voice.stop() } else if !planner.ready && mode == .server { mode = .local }
        }
        .onChange(of: editURL) { _, show in if show { voice.stop() } }
        .alert(L10n.t("웹 주소", "Web address"), isPresented: $editURL) {
            TextField("https://example.org", text: $address).keyboardType(.URL)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
            Button(L10n.t("열기", "Open")) {
                if let url = Local.https(address) { driver.open(url) }
                else { addressError = true }
            }
            Button(L10n.t("취소", "Cancel"), role: .cancel) {}
        } message: { Text(L10n.t("HTTPS 웹사이트를 임시 브라우저에서 열어요.", "Open an HTTPS site in a temporary browser.")) }
        .alert(L10n.t("유효한 HTTPS 주소를 입력하세요.", "Enter a valid HTTPS address."), isPresented: $addressError) { Button(L10n.t("닫기", "Close")) {} }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(item: $driver.approval) { offer in
            NavigationStack {
                List {
                    Section(L10n.t("실행할 동작", "Action")) {
                        Text(offer.title).font(.title3.bold())
                        if offer.step.action == .type { Text(verbatim: offer.step.text) }
                        Text(verbatim: offer.source).font(.subheadline).foregroundStyle(Tone.muted)
                    }
                    if !offer.step.message.isEmpty {
                        Section(L10n.t("AI 제안", "AI suggestion")) { Text(verbatim: offer.step.message) }
                    }
                    Section {
                        Button(L10n.t("한 번 실행", "Run once")) { driver.confirm(offer) }.accessibilityIdentifier("approve")
                        Button(L10n.t("취소", "Cancel"), role: .cancel) { driver.abort(L10n.t("취소했어요.", "Canceled.")) }
                    } footer: { Text(L10n.t("사이트에서 입력 내용을 즉시 처리할 수 있어요. 결제, 로그인, 전송은 직접 해 주세요.", "Sites can process input immediately. Handle payments, sign-in and sending yourself.")) }
                }.navigationTitle(L10n.t("실행 전 확인", "Review action")).navigationBarTitleDisplayMode(.inline)
            }.presentationDetents([.medium, .large]).interactiveDismissDisabled()
        }
        .sheet(item: $driver.disclosure) { item in
            NavigationStack {
                List {
                    Section(L10n.t("보낼 명령", "Your request")) {
                        Text(verbatim: item.body.goal)
                        ForEach(Array(item.body.history.enumerated()), id: \.offset) { _, h in Text(verbatim: h) }
                    }
                    Section(L10n.t("화면 항목 \(item.body.elements.count)개", "Page items (\(item.body.elements.count))")) {
                        ForEach(item.body.elements) { e in
                            Text(verbatim: "\(e.id) · \(e.label)" + (e.editable ? L10n.t(" (입력란)", " (text field)") : ""))
                        }
                    }
                }.navigationTitle(L10n.t("AI에 보낼 내용", "Review data for AI")).navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 12) {
                        Text(L10n.t("위 텍스트를 \(planner.endpoint?.host ?? "") 서버와 OpenAI에 보냅니다. 개인정보가 있다면 취소하세요.", "This text will go to \(planner.endpoint?.host ?? "") and OpenAI. Cancel if it includes personal information."))
                            .font(.footnote)
                        HStack {
                            Button(L10n.t("취소", "Cancel")) { driver.abort(L10n.t("전송을 취소했어요.", "Nothing was sent.")) }
                            Spacer()
                            Button(L10n.t("보내고 제안 받기", "Send for suggestion")) { driver.send(item, via: planner) }.buttonStyle(.borderedProminent)
                        }
                    }.padding().background(.regularMaterial)
                }
            }.interactiveDismissDisabled()
        }
    }
}
