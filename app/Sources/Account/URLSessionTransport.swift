import Foundation
import HeartsCore

struct URLSessionTransport: APITransport {
    /// Keeps no cookies and no cache, so that no reply stays on disk.
    private let session = URLSession(configuration: .ephemeral)

    func send(_ request: APIRequest) async throws -> APIResponse {
        var urlRequest = URLRequest(url: request.url, timeoutInterval: 20)
        urlRequest.httpMethod = request.method
        urlRequest.allHTTPHeaderFields = request.headers
        urlRequest.httpBody = request.body
        let (body, response) = try await session.data(for: urlRequest)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var headers: [String: String] = [:]
        for (name, value) in response.allHeaderFields { headers["\(name)"] = "\(value)" }
        return APIResponse(status: response.statusCode, body: body, headers: headers)
    }
}
