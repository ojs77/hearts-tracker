import Foundation
import Testing
import HeartsCore

private func emptyFile() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString).appendingPathComponent("log.txt")
}

@Test func theLogIsKeptOverARestartAndDropsTheOldestLines() async throws {
    let file = emptyFile()
    let log = AppLog(file: file, maximumLines: 2)
    try await log.record(.appStarted(version: AppVersion("0.1.0")), at: start)
    try await log.record(.exportPrepared(games: 2, unreadable: 1), at: start)
    try await log.record(.unreadableGameFile(.newerSchema(2)), at: start)

    let text = await AppLog(file: file, maximumLines: 2).text()

    #expect(
        text == """
            1970-01-01T00:16:40Z export prepared: 2 games, 1 unreadable files
            1970-01-01T00:16:40Z unreadable game file: newer schema 2

            """)
}

@Test func aFailureIsLoggedWithoutTheTextOfTheError() async throws {
    let log = AppLog(file: emptyFile())
    let error = NSError(
        domain: "TestDomain", code: 7,
        userInfo: [NSLocalizedDescriptionKey: "person@example.com token-123"])

    try await log.record(.failed(.export, ErrorCode(error)), at: start)

    #expect(await log.text() == "1970-01-01T00:16:40Z export failed: TestDomain 7\n")
}

@Test func aVersionThatIsNotANumberIsNotAccepted() {
    #expect(AppVersion("person@example.com") == nil)
    #expect(AppVersion("") == nil)
}
