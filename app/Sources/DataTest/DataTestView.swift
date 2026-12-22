import SwiftUI

/// Shows that saved data stays on the phone after a restart, a renewal or a reinstall.
struct DataTestView: View {
    @State private var note = EntrySlot(store: NoteStore())
    @State private var keychain = EntrySlot(store: KeychainStore())

    var body: some View {
        List {
            Section {
                Button("Save both") {
                    let entry = SavedEntry.new()
                    note.save(entry)
                    keychain.save(entry)
                }
            } footer: {
                Text("Save, then write down the values. Check them again after a restart, a renewal or a reinstall.")
            }
            EntrySection(title: "Note file", identifier: "note", slot: note)
            EntrySection(title: "Keychain", identifier: "keychain", slot: keychain)
        }
        .navigationTitle("Data test")
        .onAppear {
            note.reload()
            keychain.reload()
        }
    }
}

private struct EntrySection: View {
    let title: String
    let identifier: String
    let slot: EntrySlot

    var body: some View {
        Section(title) {
            Text(slot.entry?.value ?? "Not saved")
                .font(.title2.monospaced())
                .accessibilityIdentifier("\(identifier)-value")
            Text(savedAt)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("\(identifier)-saved-at")
            if let problem = slot.problem {
                Text(problem)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("\(identifier)-problem")
            }
        }
    }

    private var savedAt: String {
        guard let date = slot.entry?.savedAt else { return "No save time" }
        return "Saved \(date.formatted(date: .abbreviated, time: .standard))"
    }
}
