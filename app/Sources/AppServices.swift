import Foundation
import HeartsCore

/// The one game store and the one log of the app. Every screen uses these.
enum AppServices {
    /// A game directory has one store, so that there is one writer of game files.
    static let gameStore = GameStore(
        directory: URL.applicationSupportDirectory.appending(path: "Games", directoryHint: .isDirectory))
    static let log = AppLog(file: URL.applicationSupportDirectory.appending(path: "app-log.txt"))
}
