import Foundation
import HeartsCore
import XCTest

final class SignInConfigurationTests: XCTestCase {
    private let clientID = "123-abc.apps.googleusercontent.com"
    private let scheme = "com.googleusercontent.apps.123-abc"

    private func info(
        clientID: String?, baseURL: String?, schemes: [String]
    ) -> [String: Any] {
        var info: [String: Any] = ["CFBundleURLTypes": [["CFBundleURLSchemes": schemes]]]
        info["GIDClientID"] = clientID
        info["HeartsAPIBaseURL"] = baseURL
        return info
    }

    func testACompleteBuildIsSetUp() throws {
        let configuration = try XCTUnwrap(
            SignInConfiguration(
                info: info(clientID: clientID, baseURL: "https://api.example.com", schemes: [scheme])))

        XCTAssertEqual(configuration.clientID, clientID)
        XCTAssertEqual(configuration.apiBaseURL.absoluteString, "https://api.example.com")
    }

    func testAnIncompleteBuildIsNotSetUp() {
        let base = "https://api.example.com"
        let incomplete = [
            [:],
            info(clientID: nil, baseURL: base, schemes: [scheme]),
            info(clientID: "", baseURL: base, schemes: [scheme]),
            info(clientID: clientID, baseURL: nil, schemes: [scheme]),
            info(clientID: clientID, baseURL: "", schemes: [scheme]),
            // The session token must not travel without TLS.
            info(clientID: clientID, baseURL: "http://api.example.com", schemes: [scheme]),
            // The Google library stops the app when its URL scheme is missing.
            info(clientID: clientID, baseURL: base, schemes: []),
        ]

        for (index, values) in incomplete.enumerated() {
            XCTAssertNil(SignInConfiguration(info: values), "case \(index)")
        }
    }
}
