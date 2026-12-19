import Foundation
import SwiftUI

struct RequestBody: Encodable {
    let platform = "iphone"
    let goal: String
    let elements: [Element]
    let history: [String]
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class Planner: ObservableObject {
    @Published var address = ""
    @Published var token = ""

    var endpoint: URL? {
        guard let u = URLComponents(string: address.clean), let host = u.host, !host.isEmpty,
              u.password == nil, u.user == nil, u.query == nil, u.fragment == nil,
              u.scheme == "https" || (u.scheme == "http" && ["localhost", "127.0.0.1"].contains(host)),
              let url = u.url else { return nil }
        return url.appending(path: "v1/plan")
    }

    var ready: Bool {
        endpoint != nil && token.range(of: #"^[a-zA-Z0-9._~-]{32,128}$"#, options: .regularExpression) != nil
            && !token.lowercased().hasPrefix("sk-")
    }

    func step(_ body: RequestBody) async throws -> Proposal {
        guard ready, let endpoint else { throw Issue.connection }
        var req = URLRequest(url: endpoint, timeoutInterval: 23)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 8192 else { throw Issue.connection }
        guard let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(response.keys) == ["action", "id", "text", "message"],
              let proposal = try? JSONDecoder().decode(Proposal.self, from: data),
              !proposal.message.clean.isEmpty else { throw Issue.invalid }
        if let item = try proposal.checked(in: body.elements) {
            guard body.elements.filter({ $0.label.key == item.label.key }).count == 1 else { throw Issue.multiple }
            guard proposal.action != .tap || !item.editable else { throw Issue.invalid }
        }
        if proposal.action == .type {
            guard body.goal.contains(proposal.text),
                  proposal.text.rangeOfCharacter(from: .controlCharacters) == nil else { throw Issue.sensitive }
        }
        return proposal
    }
}
