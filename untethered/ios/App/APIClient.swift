import Foundation

/// Talks to the Untethered backend (backend/ folder, deployed on Vercel).
struct APIClient {
    static let shared = APIClient()

    let baseURL: URL = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "UntetheredAPIBaseURL") as? String ?? ""
        return URL(string: raw) ?? URL(string: "https://example.invalid")!
    }()

    struct APIError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    struct BrickResponse: Decodable {
        let brickId: String
        let token: String
        let autoUnlockAt: Double   // ms since 1970
        let devPin: String?
    }

    private struct OK: Decodable { let ok: Bool }
    private struct ErrorBody: Decodable { let error: String }

    func brick(userName: String, friends: [Friend], hours: Int) async throws -> BrickResponse {
        try await post("brick", [
            "userName": userName,
            "friends": friends.map { ["name": $0.name, "phone": $0.phone] },
            "autoUnlockHours": hours,
        ])
    }

    func unlock(brick: BrickState, pin: String) async throws {
        let _: OK = try await post("unlock", ["brickId": brick.brickId, "token": brick.token, "pin": pin])
    }

    enum Event: String { case emergency, override, auto, tamper }

    func report(_ event: Event, brick: BrickState, reason: String? = nil, problems: Int? = nil) async throws {
        var body: [String: Any] = ["brickId": brick.brickId, "token": brick.token, "type": event.rawValue]
        if let reason { body["reason"] = reason }
        if let problems { body["problems"] = problems }
        let _: OK = try await post("event", body)
    }

    private func post<T: Decodable>(_ path: String, _ body: [String: Any]) async throws -> T {
        var req = URLRequest(url: baseURL.appendingPathComponent("api").appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 20

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError(message: "Couldn't reach the Untethered server. Check your connection.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let msg = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error ?? "Server error (\(status))"
            throw APIError(message: msg)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
