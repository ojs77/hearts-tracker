import Foundation
import HeartsCore

/// The signature of the installed app. A simulator app has no profile, so there is no date.
struct AppSignature {
    var expirationDate: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
            let data = try? Data(contentsOf: url)
        else { return nil }
        return ProvisioningProfile(data: data)?.expirationDate
    }
}
