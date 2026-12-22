import Testing
import HeartsCore

@Test func aNewGameIsPlayedToOneHundredByDefault() {
    #expect(GameRules().target == 100)
}

@Test func theTargetCanBeChosenWhenAGameStarts() {
    #expect(GameRules(target: 50).target == 50)
}
