import SwiftUI

@main
struct SmartuseApp: App {
    @StateObject private var planner = Planner()
    @AppStorage(L10n.key) private var language = "system"
    var body: some Scene {
        WindowGroup {
            HomeView().id(language)
                .environment(\.locale, L10n.locale)
                .environmentObject(planner).tint(Tone.blue).preferredColorScheme(.light)
        }
    }
}

private enum Page: Identifiable {
    case browser(URL?, String), scan(String), guide, settings, examples
    var id: String {
        switch self {
        case .browser: return "browser"
        case .scan: return "scan"
        case .guide: return "guide"
        case .settings: return "settings"
        case .examples: return "examples"
        }
    }
}
private struct AppLink: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
}

struct HomeView: View {
    @Environment(\.scenePhase) var phase
    @Environment(\.openURL) var openURL
    @StateObject private var voice = Voice()
    @State private var command = ""
    @State private var page: Page?
    @State private var link: AppLink?

    private func launch(_ value: String) {
        guard !value.clean.isEmpty else { return }
        voice.stop()
        command = ""
        switch Local.route(value) {
        case .screenshot(let q): page = .scan(q)
        case .web(let url, let goal): page = .browser(url, goal)
        case .guide: page = .guide
        case .help: page = .examples
        case .launch(let url, let name): link = AppLink(url: url, title: name)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 9) {
                    Mark()
                    Text("Smartuse").font(.system(size: 27, weight: .bold)).tracking(-0.8)
                    Spacer()
                    Button { page = .settings } label: {
                        Image(systemName: "gearshape").font(.system(size: 20, weight: .medium))
                            .frame(width: 44, height: 44).background(.white, in: Circle())
                    }.accessibilityLabel(L10n.t("설정", "Settings")).accessibilityIdentifier("home.settings")
                }.padding(.top, 12).padding(.bottom, 22)
                VoiceHero(listening: voice.active) {
                    voice.toggle(update: { command = $0 }, submit: launch)
                }
                CommandBar(text: $command, placeholder: L10n.t("명령 또는 웹 주소 입력", "Command or web address"), submit: { launch(command) })
                    .padding(.top, 13)
                if let issue = voice.issue {
                    Text(issue).font(.footnote).foregroundStyle(Tone.muted).padding(.top, 12)
                }
                HStack {
                    Text(L10n.t("작업 공간", "Workspaces")).font(.title3.bold())
                    Spacer()
                    Button { page = .examples } label: {
                        HStack(spacing: 4) {
                            Text(L10n.t("명령 예시", "Examples")).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }.foregroundStyle(Tone.blue).frame(minHeight: 44)
                    }
                }.padding(.top, 20).padding(.bottom, 7)
                VStack(spacing: 0) {
                    row(L10n.t("웹 작업실", "Web workspace"), L10n.t("화면에서 찾고, 누르고, 입력하기", "Find, tap and type on a page"), "safari.fill", Tone.blue, "web") {
                        page = .browser(nil, "")
                    }
                    Divider().padding(.leading, 78)
                    row(L10n.t("화면에서 찾기", "Find in a screenshot"), L10n.t("스크린샷 속 글자와 위치 확인", "Locate text in an image"), "text.viewfinder",
                        Color(red: 0.01, green: 0.57, blue: 0.47), "scan") { page = .scan("") }
                    Divider().padding(.leading, 78)
                    row(L10n.t("화면 가이드", "Screen guide"), L10n.t("다른 앱의 화면 안내 설정", "Get guidance in another app"), "dot.scope",
                        Color(red: 0.49, green: 0.29, blue: 0.94), "guide") { page = .guide }
                }.background(.white, in: RoundedRectangle(cornerRadius: 26))
                .shadow(color: Tone.ink.opacity(0.035), radius: 14, y: 6)
            }.padding(.horizontal, 20).padding(.bottom, 22)
        }
        .foregroundStyle(Tone.ink).background(Tone.paper.ignoresSafeArea())
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: phase) { _, state in if state == .background { voice.stop() } }
        .sheet(item: $page) { screen in
            switch screen {
            case .settings: SettingsView(showLanguage: true)
            case .examples: ExamplesView { value in
                page = nil
                command = value
            }
            case .browser(let url, let goal): WebWorkspace(url: url, initial: goal)
            case .scan(let query): ScreenshotView(initialQuery: query)
            case .guide: BridgeView()
            }
        }
        .onChange(of: page?.id) { _, p in if p != nil { voice.stop() } }
        .alert(item: $link) { item in
            let shortcut = item.url.scheme == "shortcuts"
            return Alert(title: Text(item.title),
                         message: Text(shortcut ? L10n.t("단축어에 포함된 모든 동작이 실행될 수 있어요. 직접 만든 단축어만 실행하세요.", "The shortcut may run all its actions. Only run shortcuts you created.") :
                            L10n.t("검색어를 Apple 지도에 전달합니다.", "Your search will be sent to Apple Maps.")),
                         primaryButton: .default(Text(L10n.t("계속", "Continue"))) {
                             openURL(item.url) { success in
                                 if !success { voice.issue = L10n.t("연결할 앱을 열지 못했어요.", "Couldn’t open the app.") }
                             }
                         }, secondaryButton: .cancel(Text(L10n.t("취소", "Cancel"))))
        }
    }

    private func row(_ title: String, _ caption: String, _ icon: String, _ color: Color,
                     _ key: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 23, weight: .medium))
                    .frame(width: 47, height: 47)
                    .foregroundStyle(color).background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(caption).font(.subheadline).foregroundStyle(Tone.muted)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Tone.muted.opacity(0.65))
            }.padding(17).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("home." + key)
    }
}

struct SettingsView: View {
    var showLanguage = false
    @AppStorage(L10n.key) private var language = "system"
    @EnvironmentObject private var planner: Planner
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                if showLanguage {
                    Section {
                        Picker(L10n.t("앱 언어", "App language"), selection: $language) {
                            Text(L10n.t("자동", "System")).tag("system")
                            Text("한국어").tag("ko")
                            Text("English").tag("en")
                        }.pickerStyle(.segmented).accessibilityIdentifier("language.picker")
                    } header: { Text("Language · 언어") }
                    footer: { Text(L10n.t("화면과 음성 인식에 함께 적용돼요. 시스템 권한 창은 iPhone 언어를 따릅니다.", "Applies to the app and speech recognition. Permission prompts follow your iPhone settings.")) }
                }
                Section(L10n.t("기본 모드", "Default mode")) {
                    Label(L10n.t("한국어 음성 인식 · 기기 내 처리", "English speech recognition on iPhone"), systemImage: "mic.fill")
                    Label(L10n.t("스크린샷 분석 · 기기 내 처리", "Screenshot analysis on iPhone"), systemImage: "text.viewfinder")
                    Text(L10n.t("음성과 사진은 Smartuse에 저장하지 않아요. 웹사이트를 열거나 지도와 단축어를 실행할 때 해당 서비스로 요청이 전달돼요.", "Smartuse doesn’t save your voice or photos. Websites, Maps and Shortcuts receive the requests you make through them."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section(L10n.t("기기 내 AI", "On-device AI")) {
                    Label(OnDevice.available ? L10n.t("Apple Intelligence 사용 가능", "Apple Intelligence is available") : L10n.t("Apple Intelligence를 사용할 수 없음", "Apple Intelligence is unavailable"),
                          systemImage: "sparkles")
                    Text(L10n.t("지원 기기에서 Apple Intelligence를 켜면 웹 작업실 왼쪽 아래의 기기 메뉴에서 선택할 수 있어요. 서버로 항목을 보내지 않아요.", "On a supported iPhone, turn on Apple Intelligence and choose it from the Local menu in the web workspace. Page labels stay on your device."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    TextField("https://example.org", text: $planner.address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    SecureField(L10n.t("Smartuse 세션 토큰", "Smartuse session token"), text: $planner.token).privacySensitive()
                    if planner.ready {
                        Label(L10n.t("웹 작업실에서 AI 제안 사용 가능", "Ready for AI suggestions"), systemImage: "checkmark.circle.fill").foregroundStyle(Tone.blue)
                    } else if !planner.address.isEmpty || !planner.token.isEmpty {
                        Text(L10n.t("HTTPS 주소와 32자 이상 세션 토큰을 확인하세요. OpenAI 키를 입력하지 마세요.", "Check the HTTPS address and use a session token of 32 or more characters. Never enter an OpenAI key here."))
                            .font(.footnote)
                    }
                    Button(L10n.t("연결 정보 지우기", "Clear connection details"), role: .destructive) { planner.token = ""; planner.address = "" }
                } header: { Text(L10n.t("선택 기능 · AI 제안", "Optional AI suggestions")) } footer: {
                    Text(L10n.t("직접 운영하는 Smartuse 서버 주소와 토큰을 입력하세요. 연결 정보는 앱을 종료하면 사라져요. 매 요청 전 보낼 명령과 항목을 확인합니다. 서버에서 OpenAI API 요금이 발생할 수 있어요.", "Use your own Smartuse server and token. They are cleared when the app quits. You review each request before sending. OpenAI API charges may apply."))
                }
                Section { Text("Smartuse for iPhone  ·  0.2.0").font(.footnote) }
            }.navigationTitle(L10n.t("설정", "Settings")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(L10n.t("완료", "Done")) { dismiss() } }
        }
    }
}

private struct ExamplesView: View {
    var choose: (String) -> Void
    @Environment(\.dismiss) var dismiss
    private let examples = [L10n.t("강릉 찾아줘", "Find Gangneung"), L10n.t("부산 눌러줘", "Tap Busan"), L10n.t("제주 입력해 줘", "Type Jeju"), L10n.t("스크린샷에서 배터리 찾아줘", "Find Battery in a screenshot"),
                            L10n.t("지도에서 서울숲 찾아줘", "Find Seoul Forest in Maps"), L10n.t("웹에서 한강 자전거길 검색해 줘", "Search the web for Seoul bike trails"), L10n.t("단축어 출근 준비 실행", "Run shortcut Morning Routine")]
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(examples, id: \.self) { example in
                        Button { choose(example) } label: {
                            HStack { Text(example); Spacer(); Image(systemName: "arrow.up.left") }
                        }.padding(.vertical, 5)
                    }
                } header: { Text(L10n.t("고르면 입력창에 복사돼요", "Tap to fill in the command")) } footer: {
                    Text(L10n.t("처음 세 명령은 연습 페이지에서 실행해요. 실제 사이트를 열려면 홈에서 웹 주소를 먼저 입력하세요. 단축어는 iPhone에 저장한 이름과 같아야 해요.", "Try the first three commands on the practice page. To work on a real site, enter its address on Home first. Shortcuts must match a saved name on this iPhone."))
                }
            }.navigationTitle(L10n.t("명령 예시", "Examples")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(L10n.t("닫기", "Close")) { dismiss() } }
        }
    }
}
