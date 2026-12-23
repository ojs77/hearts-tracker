import HeartsCore
import SwiftUI

/// Chooses the players, in seat order, and the target of a new game.
struct NewGameView: View {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var chosen: [PlayerID] = []
    @State private var newName = ""
    @State private var target = ""
    @State private var nameProblem: String?

    var body: some View {
        List {
            // The text fields come first, so the keyboard does not cover them.
            Section {
                addPlayerRow
                targetRow
            } footer: {
                if let nameProblem {
                    Text(nameProblem).foregroundStyle(Theme.accent)
                }
            }
            Section {
                ForEach(scorebook.roster.regulars) { playerRow($0) }
            } header: {
                Text("Players, in seat order")
            } footer: {
                Text("Choose 4 to 6 players. Swipe to remove a player from this list.")
            }
        }
        .navigationTitle("New game")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button("Start game", action: start)
                .buttonStyle(.wide)
                .disabled(!GameRules.allowedPlayers.contains(chosen.count) || targetPoints == nil)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.background)
        }
    }

    private var addPlayerRow: some View {
        HStack {
            TextField("New player name", text: $newName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { addPlayer() }
                .accessibilityIdentifier("New player name")
            Button("Add player", action: addPlayer)
                .buttonStyle(.borderless)
                .disabled(newName.isEmpty || !scorebook.canChangePlayers)
        }
    }

    private var targetRow: some View {
        HStack {
            Text("Play to")
                .accessibilityHidden(true)
            TextField("\(GameRules.defaultTarget)", text: $target)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel("Points to play to")
                .accessibilityIdentifier("Points to play to")
        }
    }

    private func playerRow(_ player: Player) -> some View {
        let seat = chosen.firstIndex(of: player.id)
        return Button {
            toggle(player.id)
        } label: {
            HStack {
                Text(player.name)
                    .foregroundStyle(Color.primary)
                Spacer()
                if let seat {
                    Image(systemName: "\(seat + 1).circle.fill")
                        .font(.title2)
                }
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(player.name)
        .accessibilityAddTraits(seat == nil ? [] : .isSelected)
        .swipeActions {
            Button("Remove", role: .destructive) {
                chosen.removeAll { $0 == player.id }
                scorebook.removePlayer(player.id)
            }
        }
    }

    /// Nil when the text is not a permitted target.
    private var targetPoints: Int? {
        if target.isEmpty { return GameRules.defaultTarget }
        return Int(target).flatMap { GameRules.allowedTargets.contains($0) ? $0 : nil }
    }

    private func toggle(_ id: PlayerID) {
        if chosen.contains(id) {
            chosen.removeAll { $0 == id }
        } else if chosen.count < GameRules.allowedPlayers.upperBound {
            chosen.append(id)
        }
    }

    private func addPlayer() {
        guard !newName.isEmpty else { return }
        do {
            let player = try scorebook.addPlayer(newName)
            newName = ""
            nameProblem = nil
            if !chosen.contains(player.id) { toggle(player.id) }
        } catch {
            nameProblem = message(for: error)
        }
    }

    private func message(for error: any Error) -> String {
        switch error as? PlayerError {
        case .emptyName?: "Type a name."
        case .nameTooLong?: "Use at most \(PlayerRoster.maximumNameLength) characters."
        case .duplicateName?: "This name is in the list."
        case .nameHasAtSign?: "Names are public. Do not use \"@\"."
        case .tooManyRegulars?:
            "The list is full. It holds \(PlayerRoster.maximumRegulars) players. Remove one first."
        case nil: "The player cannot be added."
        }
    }

    private func start() {
        guard let targetPoints,
            let id = scorebook.startGame(players: chosen, target: targetPoints)
        else { return }
        navigator.path = [.score(id)]
    }
}
