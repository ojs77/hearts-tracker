import HeartsCore
import Testing

private let four = Array(seats.prefix(4))

@Test func oneTapForEachPlayerGivesACompleteRound() throws {
    var draft = RoundDraft(players: four)
    #expect(draft.selected == four[0])
    draft.toggleQueen()
    draft.takeHearts(5)
    #expect(draft.selected == four[1])
    #expect(draft.heartsAvailable == 8)
    draft.takeHearts(4)
    #expect(draft.round == nil)
    draft.takeHearts(3)

    let round = try #require(draft.round)
    #expect(four.map { round.points(for: $0) } == [18, 4, 3, 1])
    #expect(draft.selected == nil)
}

@Test func impossibleHeartCountsAreRefused() {
    var draft = RoundDraft(players: four)
    draft.takeHearts(10)
    draft.takeHearts(4)

    #expect(draft.selected == four[1])
    #expect(draft.hearts(of: four[1]) == nil)
    #expect(draft.heartsAvailable == 3)
}

@Test func theLastPlayerGetsTheQueenWhenNobodyElseHasHer() throws {
    var draft = RoundDraft(players: four)
    for count in [5, 4, 3] { draft.takeHearts(count) }

    #expect(try #require(draft.round).queenHolder == four[3])
}

@Test func shootingTheMoonFillsTheWholeRound() throws {
    var draft = RoundDraft(players: four)
    draft.select(four[2])
    draft.shootMoon()

    #expect(four.map { draft.points(of: $0) } == [26, 26, 0, 26])
    #expect(try #require(draft.round).moonShooter == four[2])
}

@Test func anEditedRoundKeepsItsIdentityAndCanMoveHearts() throws {
    let saved = round([4, 9, 0, 0], queen: 0)
    var draft = RoundDraft(players: four, editing: saved)
    #expect(draft.round == saved)

    draft.select(four[1])
    draft.takeHearts(3)
    #expect(draft.round == nil)
    #expect(draft.heartsMissing == 6)
    draft.select(four[2])
    draft.takeHearts(6)

    let edited = try #require(draft.round)
    #expect(edited.id == saved.id)
    #expect(four.map { edited.points(for: $0) } == [17, 3, 6, 0])
}
