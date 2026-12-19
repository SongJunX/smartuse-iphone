import SwiftUI
import WebKit

struct BrowserSurface: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

enum PlanningMode {
    case local, device, server
}

struct Approval: Identifiable {
    let id = UUID()
    let epoch: Int
    let step: Proposal
    let element: Element?
    let goal: String
    let source: String

    var title: String {
        switch step.action {
        case .tap: return L10n.t("‘\(element?.label ?? "")’ 누르기", "Tap “\(element?.label ?? "")”")
        case .type: return L10n.t("‘\(element?.label ?? "")’에 입력", "Type into “\(element?.label ?? "")”")
        case .back: return L10n.t("이전 페이지로", "Go back")
        case .scrollDown: return L10n.t("아래로 스크롤", "Scroll down")
        case .scrollUp: return L10n.t("위로 스크롤", "Scroll up")
        case .find: return L10n.t("‘\(element?.label ?? "")’ 표시", "Highlight “\(element?.label ?? "")”")
        case .done, .ask: return L10n.t("안내", "Guidance")
        }
    }
}

struct Disclosure: Identifiable {
    let id = UUID()
    let epoch: Int
    let body: RequestBody
    let source: String
}

@MainActor final class Browser: NSObject, ObservableObject, WKNavigationDelegate {
    let web: WKWebView
    @Published var domain = L10n.t("연습 페이지", "Practice page")
    @Published var status = L10n.t("화면에서 할 일을 말해 주세요.", "What would you like to do?")
    @Published var approval: Approval?
    @Published var disclosure: Disclosure?
    @Published var loading = true
    @Published var busy = false
    @Published var address = ""
    @Published var lastGoal = ""
    @Published var history: [String] = []
    @Published var cursor = PointerPosition(x: 0.18, y: 0.52)
    @Published var pressing = false
    @Published var completed = false
    private let sandboxDemo: Bool
    private var demoVisible = false
    private var epoch = 0
    private var operation: Task<Void, Never>?
    private var initialCommand: String

    init(url: URL?, initial: String, sandboxDemo: Bool = false) {
        self.sandboxDemo = sandboxDemo
        initialCommand = initial
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        settings.mediaTypesRequiringUserActionForPlayback = .all
        let path = Bundle.main.url(forResource: "Controls", withExtension: "js")!
        let script = try! String(contentsOf: path, encoding: .utf8)
        settings.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart,
                                                                  forMainFrameOnly: true, in: .defaultClient))
        web = WKWebView(frame: .zero, configuration: settings)
        super.init()
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        if let url, !sandboxDemo { open(url) }
        else { practice() }
    }

    func practice() {
        abort()
        history = []
        lastGoal = ""
        let path = Bundle.main.url(forResource: "Practice", withExtension: "html")!
        loading = true
        let html = try! String(contentsOf: path, encoding: .utf8)
        web.loadHTMLString(html.replacingOccurrences(of: "__LOCALE__", with: L10n.english ? "en" : "ko"), baseURL: nil)
    }

    func open(_ url: URL) {
        guard !sandboxDemo, Local.https(url.absoluteString) != nil else { status = L10n.t("HTTPS 주소만 열 수 있어요.", "Only HTTPS addresses are supported."); return }
        abort()
        lastGoal = ""
        history = []
        loading = true
        web.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, navigationAction.targetFrame != nil,
              url.absoluteString == "about:blank" || (!sandboxDemo && Local.https(url.absoluteString) != nil) else {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        abort()
        loading = true
        status = L10n.t("페이지를 여는 중…", "Opening page…")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false
        domain = web.url?.host ?? L10n.t("연습 페이지", "Practice page")
        address = web.url?.scheme == "https" ? web.url!.absoluteString : ""
        status = address.isEmpty ? L10n.t("‘강릉 찾아줘’라고 말해 보세요.", "Try “Find Gangneung”.") : L10n.t("보이는 버튼이나 입력란을 말해 보세요.", "Name a visible button or text field.")
        if sandboxDemo {
            if demoVisible { playDemo() }
            return
        }
        if !initialCommand.isEmpty {
            let command = initialCommand
            initialCommand = ""
            run(command, mode: .local)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loading = false
        status = L10n.t("페이지를 열지 못했어요. 주소를 확인해 주세요.", "Couldn’t open the page. Check its address.")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled {
            self.webView(webView, didFail: navigation, withError: error)
        }
    }

    func abort(_ message: String? = nil) {
        epoch += 1
        operation?.cancel()
        operation = nil
        pressing = false
        busy = false
        disclosure = nil
        approval = nil
        if let message { status = message }
    }

    private func inspect() async throws -> [Element] {
        let result = try await web.callAsyncJavaScript("return smartuse.inspect()", arguments: [:],
                                                       in: nil, contentWorld: .defaultClient)
        guard let json = result as? String else { throw Issue.invalid }
        return try JSONDecoder().decode([Element].self, from: Data(json.utf8))
    }

    func run(_ goal: String, mode: PlanningMode) {
        guard !loading, !goal.clean.isEmpty else { return }
        abort()
        if ["멈춰","그만","중지","취소","stop","cancel"].contains(goal.key) { status = L10n.t("중지했어요.", "Stopped."); return }
        if goal.utf16.count > 500 { status = L10n.t("더 짧게 말씀해 주세요.", "Please use a shorter command."); return }
        let current = epoch
        busy = true
        status = L10n.t("화면 확인 중…", "Checking the page…")
        operation = Task {
            do {
                let elements = try await inspect()
                guard current == epoch else { return }
                if mode != .local {
                    guard !Local.privateText(goal) else { throw Issue.sensitive }
                    let previous = lastGoal == goal ? history : []
                    let body = RequestBody(goal: goal, elements: elements.filter { !Local.privateText($0.label) },
                                           history: previous.filter { !Local.privateText($0) })
                    if mode == .device {
                        status = L10n.t("iPhone에서 다음 단계를 찾고 있어요…", "Finding the next step on your iPhone…")
                        let step = try await OnDevice.step(body)
                        guard current == epoch else { return }
                        try await offer(step, items: body.elements, goal: goal, remote: true, current: current)
                    } else {
                        disclosure = Disclosure(epoch: current, body: body, source: domain)
                        status = L10n.t("보낼 항목을 검토해 주세요.", "Review the items before sending.")
                    }
                } else {
                    let step = try Local.propose(goal, on: elements)
                    try await offer(step, items: elements, goal: goal, remote: false, current: current)
                }
            } catch { if current == epoch { status = error.localizedDescription } }
            if current == epoch { busy = false }
        }
    }

    func send(_ review: Disclosure, via planner: Planner) {
        guard disclosure?.id == review.id, review.epoch == epoch else { return }
        disclosure = nil
        busy = true
        status = L10n.t("AI 제안을 기다리고 있어요…", "Waiting for a suggestion…")
        operation = Task {
            do {
                let step = try await planner.step(review.body)
                guard review.epoch == epoch else { return }
                try await offer(step, items: review.body.elements, goal: review.body.goal, remote: true, current: epoch)
            } catch { if review.epoch == epoch { status = error.localizedDescription } }
            if review.epoch == epoch { busy = false }
        }
    }

    private func offer(_ step: Proposal, items: [Element], goal: String, remote: Bool, current: Int) async throws {
        let target = try step.checked(in: items)
        if step.action == .ask || step.action == .done {
            status = "AI · " + step.message
            return
        }
        if let target {
            try await aim(target.id, current: current)
            try await operate(id: target.id, action: "find", text: "")
            guard current == epoch else { return }
            if step.action == .find { status = L10n.t("‘\(target.label)’ 위치를 표시했어요.", "Highlighted “\(target.label)”."); return }
        }
        let offer = Approval(epoch: current, step: step, element: target, goal: goal, source: domain)
        if !remote && [.scrollDown, .scrollUp, .back].contains(step.action) {
            try navigate(step.action)
            status = offer.title
        } else {
            approval = offer
            status = L10n.t("실행할 내용을 확인해 주세요.", "Check the action before running it.")
        }
    }

    private func navigate(_ action: Proposal.Action) throws {
        if action == .back {
            guard web.canGoBack else { throw Issue.none(L10n.t("이전 페이지", "Previous page")) }
            web.goBack()
            return
        }
        let scroll = web.scrollView
        let y = scroll.contentOffset.y + scroll.bounds.height * (action == .scrollDown ? 0.72 : -0.72)
        let end = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.setContentOffset(CGPoint(x: 0, y: min(end, max(0, y))), animated: true)
    }

    private func operate(id: Int, action: String, text: String) async throws {
        let result = try await web.callAsyncJavaScript("return smartuse.use(id, action, text)",
            arguments: ["id": id, "action": action, "text": text], in: nil, contentWorld: .defaultClient)
        if (result as? Bool) != true { throw Issue.stale }
    }

    func confirm(_ item: Approval) {
        guard item.epoch == epoch, item.id == approval?.id else { return }
        approval = nil
        busy = true
        operation = Task {
            defer { if item.epoch == epoch { busy = false } }
            guard item.epoch == epoch, (web.url?.host ?? L10n.t("연습 페이지", "Practice page")) == item.source else { return }
            do {
                if let target = item.element {
                    try await operate(id: target.id, action: item.step.action.rawValue, text: item.step.text)
                } else { try navigate(item.step.action) }
                guard item.epoch == epoch else { return }
                if lastGoal != item.goal { history.removeAll() }
                lastGoal = item.goal
                history = Array((history + [String(item.title.prefix(75))]).suffix(6))
                status = L10n.t("동작 요청 · \(item.title)", "Action requested · \(item.title)")
            } catch { if epoch == item.epoch { status = error.localizedDescription } }
        }
    }
}

extension Browser {
    private func aim(_ id: Int, current: Int) async throws {
        let answer = try await web.callAsyncJavaScript("return smartuse.aim(id)", arguments: ["id": id],
                                                       in: nil, contentWorld: .defaultClient)
        guard current == epoch, let point = answer as? [NSNumber], point.count == 2,
              point.allSatisfy({ (0...1).contains($0.doubleValue) }) else { throw Issue.stale }
        let next = PointerPosition(x: point[0].doubleValue, y: point[1].doubleValue)
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 0.18)) { cursor = next }
    }

    func movePointer(_ delta: CGSize) {
        guard !busy, !loading, approval == nil, disclosure == nil else { return }
        cursor.move(delta, over: CGSize(width: 185, height: 178))
    }

    /// Manual clicks use the same isolated element snapshot and review policy as typed commands.
    func clickPointer() {
        guard !busy, !loading, approval == nil, disclosure == nil else { return }
        abort()
        let current = epoch
        busy = true
        operation = Task {
            defer { if epoch == current { busy = false; pressing = false } }
            do {
                let elements = try await inspect()
                guard epoch == current else { return }
                let value = try await web.callAsyncJavaScript("return smartuse.hit(x,y)",
                    arguments: ["x":cursor.x, "y":cursor.y], in: nil, contentWorld: .defaultClient)
                guard epoch == current else { return }
                guard let id = value as? Int, let item = elements.first(where: { $0.id == id }), !item.editable
                else { status = L10n.t("버튼이나 링크를 가리켜 주세요.", "Point at a button or link."); return }
                let proposal = Proposal(action: .tap, id: id)
                if sandboxDemo {
                    _ = try proposal.checked(in: elements)
                    try await demoStep(proposal, current: current)
                    completed = false
                    status = L10n.t("‘\(item.label)’ 클릭", "Clicked “\(item.label)”")
                } else {
                    try await offer(proposal, items: elements, goal: item.label, remote: false, current: current)
                }
            } catch { if epoch == current { status = error.localizedDescription } }
        }
    }

    // Only the dedicated, navigation-locked offline document can run without confirmation sheets.
    private func demoStep(_ step: Proposal, current: Int) async throws {
        guard current == epoch, sandboxDemo, web.url?.absoluteString == "about:blank",
              let id = step.id, step.action == .tap || step.action == .type else { throw Issue.stale }
        pressing = true
        try await operate(id: id, action: step.action.rawValue, text: step.text)
        try await Task.sleep(for: .milliseconds(110))
        guard current == epoch else { throw Issue.stale }
        pressing = false
    }

    func showDemo() {
        guard sandboxDemo else { return }
        demoVisible = true
        guard !loading else { return }
        if web.url == nil { practice() }
        else { playDemo() }
    }

    func hideDemo() {
        demoVisible = false
        abort()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        abort()
        if sandboxDemo { practice() }
        else { loading = false; status = L10n.t("페이지를 다시 열어 주세요.", "Please reload the page.") }
    }

    func playDemo() {
        guard sandboxDemo, demoVisible, !loading else { return }
        abort()
        completed = false
        status = L10n.t("시연을 준비하고 있어요.", "Preparing the demo…")
        let current = epoch
        busy = true
        operation = Task {
            defer { if epoch == current { busy = false; pressing = false } }
            let steps = [L10n.t("강릉 눌러줘", "Tap Gangneung"), L10n.t("목록 눌러줘", "Tap List"),
                         L10n.t("제주 입력해 줘", "Type Jeju"), L10n.t("제주 눌러줘", "Tap Jeju")]
            do {
                // Reuse the already-loaded bundled page, including on Replay. Rebuild only the trip list.
                guard web.url?.absoluteString == "about:blank" else { throw Issue.stale }
                _ = try await web.evaluateJavaScript("list(); document.querySelector('main>p').hidden=true; window.scrollTo(0,0); true")
                try Task.checkCancellation()
                for (index, goal) in steps.enumerated() {
                    guard epoch == current else { return }
                    status = "\(index + 1) / \(steps.count)   \(goal)"
                    let elements = try await inspect()
                    let step = try Local.propose(goal, on: elements)
                    guard epoch == current, let target = try step.checked(in: elements) else { throw Issue.stale }
                    try await aim(target.id, current: current)
                    try await operate(id: target.id, action: "find", text: "")
                    try await Task.sleep(for: .milliseconds(340))
                    try await demoStep(step, current: current)
                    try await Task.sleep(for: .milliseconds(220))
                }
                let heading = try await web.evaluateJavaScript("document.querySelector('h1').innerText")
                guard epoch == current, heading as? String == L10n.t("제주 산책 코스", "Jeju walking route") else { throw Issue.stale }
                completed = true
                status = L10n.t("제주 산책 코스를 열었어요.", "Opened the Jeju walking route.")
            } catch { if epoch == current { status = error.localizedDescription } }
        }
    }
}
