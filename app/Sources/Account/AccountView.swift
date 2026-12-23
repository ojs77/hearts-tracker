import HeartsCore
import SwiftUI

/// Sign-in to the server. Scoring does not need it.
struct AccountView: View {
    @State private var model = AppServices.signIn.map { AccountModel(configuration: $0) }
    @Environment(SyncModel.self) private var sync

    var body: some View {
        List {
            if let model {
                AccountSections(model: model)
            } else {
                Section {
                    Text("Sign-in is not set up")
                } footer: {
                    Text("This copy of the app was built without the sign-in settings. Scoring works without sign-in.")
                }
            }
        }
        .navigationTitle("Account")
        .task { await model?.check() }
        .onChange(of: model?.state) { _, state in
            switch state {
            case .signedIn: Task { await sync.run(.signedIn) }
            // Only the line about the waiting games changes.
            case .signedOut: Task { await sync.run(.retry) }
            default: break
            }
        }
    }
}

private struct AccountSections: View {
    let model: AccountModel

    var body: some View {
        Section {
            switch model.state {
            case .working:
                ProgressView()
            case .signedOut:
                Button("Sign in with Google") { Task { await model.signIn() } }
            case .unconfirmed:
                Button("Try again") { Task { await model.check() } }
                signOutButton
            case .signedIn(let account):
                LabeledContent("Signed in", value: account.displayName ?? "No name")
                signOutButton
            }
        } footer: {
            Text("Scoring works without sign-in.")
        }
        if case .signedIn(let account) = model.state {
            PlayerLinkSection(model: model, account: account)
        }
        if let problem = model.problem {
            Section {
                Text(problem)
                    .foregroundStyle(.red)
            }
        }
    }

    private var signOutButton: some View {
        Button("Sign out", role: .destructive) { model.signOut() }
    }
}
