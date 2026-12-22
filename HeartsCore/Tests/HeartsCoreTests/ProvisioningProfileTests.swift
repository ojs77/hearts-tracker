import Foundation
import Testing
import HeartsCore

/// A profile is a property list inside a binary signature.
private func profile(_ entries: String) -> Data {
    let list = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>\(entries)</dict>
        </plist>
        """
    return Data([0x30, 0x82, 0x00, 0xFF]) + Data(list.utf8) + Data([0xA0, 0x00, 0xFE])
}

@Test func theExpiryDateIsReadFromASignedProfile() {
    let data = profile("<key>ExpirationDate</key><date>1970-01-01T00:16:40Z</date>")

    #expect(ProvisioningProfile(data: data)?.expirationDate == start)
}

@Test(arguments: [
    Data(),
    Data("not a profile".utf8),
    Data("<?xml </plist>".utf8),
    profile("<key>Name</key><string>Test</string>"),
])
func aProfileWithNoExpiryDateGivesNothing(data: Data) {
    #expect(ProvisioningProfile(data: data) == nil)
}
