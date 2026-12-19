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
    private var epoch = 0
    private var operation: Task<Void, Never>?
    private var initialCommand: String

    init(url: URL?, initial: String) {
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
        if let url { open(url) }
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
        guard Local.https(url.absoluteString) != nil else { status = L10n.t("HTTPS 주소만 열 수 있어요.", "Only HTTPS addresses are supported."); return }
        abort()
        lastGoal = ""
        history = []
        loading = true
        web.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, navigationAction.targetFrame != nil,
              url.absoluteString == "about:blank" || Local.https(url.absoluteString) != nil else {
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
