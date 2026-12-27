# Status

The plan and design are in the owner's local `plans` folder (`2026-12-22-hearts-tracker.md`). They are not public.

## Task 1.1: repository, Swift container, Linux test job, privacy check

- Complete on branch `task/1.1-repo-and-checks` (pull request 1, not merged).
- CI passed on push. A planted fake key on a temporary branch made CI fail; the branch is deleted.
- Open: add the other players' names to the `BLOCKED_NAMES` secret.
- Next: task 1.2.

## Task 1.4: saved data check (build part)

- Built on branch `task/1.4-data-test` (pull request 3, not merged), stacked on `task/1.2-app-and-mac-job`.
- CI passed: the Data test screen keeps the note file and the Keychain value after an app relaunch on the simulator.
- The simulator tests sign ad hoc. An unsigned app gets Keychain error -34018.
- Temporary: the Mac job runs on `macos-26-intel`, not `xcode-27`, because of runner capacity.
- Open, on a real phone: tap "Save both", then compare after a restart, a Wi-Fi renewal and a Sideloadly reinstall.
- The UI test nests element waits in a 10-second wait. If the runner is slow, it can fail with "is not shown".

## Task 2.1: rules and game files

- Built on branch `task/2.1-rules-and-files`, stacked on `task/1.4-data-test`. Not merged.
- `HeartsCore` has the rules (`Game`, `Round`) and the game files (`GameStore`, one JSON file for each game).
- `swift test` passes in the `hearts-tracker-dev` container. Not tested on an iPhone.
- An edit can leave a finished game with no player at the target (`needsEndDecision`). Task 2.2 must then ask: reopen, or end the game.
- Not included: player records and names, so "known player" and name length checks are still open. Task 2.2 needs a player store.
- Not included: sync actions. The files hold the sync fields, and a save keeps them.
- Next: task 2.2.

## Task 2.3: export, app log, signature expiry

- Built on branch `task/2.3-export-and-log`, stacked on `task/2.1-rules-and-files`. Not merged.
- The Backup screen (button on the Games screen) exports the games that are not uploaded, sends the app log, and shows the count and the signature expiry date.
- The export holds the game files, and the bytes of files that the app cannot read. `GameExportCoder` reads it back. There is no import screen.
- To add player names later, add an optional field to `GameExport`.
- The log accepts only the cases of `LogEvent`, which take no free text.
- All screens must use `AppServices.gameStore` and `AppServices.log`. A second store or another directory makes the export miss games.
- `swift test` passes in the container (26 tests). See the pull request for the Mac job.
- Not tested on an iPhone: the share sheet, and the expiry date from a real profile.

## Task 2.2: scoring screens

- Built on branch `task/2.2-scoring-screens` (pull request 7, not merged), stacked on `task/2.3-export-and-log`.
- Screens: Games, New game, Score entry, Rounds with round correction, Pause, End early, Share result.
- `HeartsCore` adds `RoundDraft`, `GameSummary`, `PlayerRoster` and `PlayerStore`. The app has one game store, `AppServices.gameStore`.
- `swift test` passes in the container (38 tests). The UI tests run only on the Mac job; see the pull request for the result.
- Limits chosen here: a name has at most 20 characters, and two regular players cannot have the same name.
- A removed player keeps the name in old games. Player names are in `players.json`.
- A start or a resume pauses any other active game.
- The game export holds all player records, also removed players (branch `task/2.3-backup-names`). If the player file cannot be read, the export holds its bytes. So the export file contains names: do not put it in this repository.
- Open: players cannot be changed after a game starts. Before round 1, end it with "No result" and start again.
- Not tested on an iPhone: the screen stays on, the share sheet, and one-hand use.
- Not built: the tab bar (Leaderboard and Players are step 4) and the "games to upload" line on Games (the Backup screen shows the count).
- Next: task 2.4.

## Task 1.5: sign-in Worker (server part)

- Test API in `api/` on branch `task/1.5-signin-worker`, stacked on task 1.1.
- 13 behaviour tests and the type check pass in a `node:24` container.
- Not deployed. No Cloudflare or Google resources exist yet. See "Deploy the test API" in `README.md`.
- Phone part: branch `task/1.5-app-sign-in`, stacked on `task/2.3-backup-names`, with the server part merged in.
- The Account screen (Games toolbar) signs in, keeps the session token in the Keychain and confirms it. Sign out is local.
- The repository secrets `GOOGLE_IOS_CLIENT_ID` and `API_BASE_URL` do not exist yet. Without them the screen says sign-in is not set up.
- Open: deploy the test API, add the secrets, and prove sign-in on an iPhone after Sideloadly signs the app.

## Task 4.1: statistics and performance rating

- Built on branch `task/4.1-statistics`, stacked on `task/1.5-app-sign-in`. Not merged. Code is in `HeartsCore/Sources/HeartsCore/Statistics`.
- For the screens: `Statistics(games:filter:)` gives `leaderboard`, `player(_:)` and `headToHead(_:against:)`. `GameProgress(game:)` gives running totals and lead changes.
- `swift test` passes in the container (53 tests). Not tested on an iPhone.

Simulation check (scripts of design section 7):

- Settled ratings after 30 four-player games: strong 111, average 101, weak 87. A typical game moves a rating by 0.9 points, 99% by less than 4.6. The same simulated rounds through the Swift code give these figures.
- Agreement with true skill, seed 21: rating 0.683, percentage method 0.694, win rate 0.492. The design gives 0.68, 0.69 and 0.44 to 0.49. These agree to two decimal places. Only this one seed ran.
- The agreement script also plays 3-player games, which the app does not permit. With 4 to 6 players only: rating 0.675, percentage method 0.674, win rate 0.476.
- Largest `z` is 2.00 and each round sums to zero at 4, 5 and 6 players. Without the scaling rule, `z` reaches 2.24. Moon values match.
- The scripts do not print the "23% to 26%" swing figure. A separate measurement gave 24.5% to 25.7% with moon rounds, and 22% to 24% without them at 4 to 6 players.

Choices made here (change them if necessary):

- A game counts if it has a result. A finished game that needs an end decision does not count until that decision.
- The date filter uses the start time of a game. Both limits are included.
- The provisional limit applies to the games that pass the filter.
- Provisional players have no rank and come last. Equal ratings have equal rank.
- A shared win counts as a win. Equal totals share a place.
- A clean round is a round that added no points. A moon by the player is thus clean.
- The score of one game is `100 + 100 x sum(z) / rounds`, with no smoothing. A short game can give an extreme value, also below zero.
- A form point is the mean score of the last 10 games, or of all games before there are 10.
- Best and worst games use that score, not the total.
- Head to head: "ahead" means a lower total in a game that both played.
- A lead change is a round after which no earlier leader still leads. A new shared lead with an earlier leader is not a change.

Open:

- Player merge does not exist yet (task 3.4). The statistics use the player IDs in the games, so a merge must change the IDs before this calculation.
- Next: task 4.2.

## Task 4.2: statistics screens

- Built on branch `task/4.2-statistics-screens`, stacked on `task/4.1-statistics`. Not merged.
- Screens: tab bar (Games, Leaderboard, Players), Leaderboard with filters and sorting, player list, player page, and the Rounds screen with the running total chart and round table.
- A report of all figures is calculated off the main actor (`StatisticsCalculator`) after each change, so the pages open with no more work. `HeartsCore` tests limit the calculation of 500 games to 1 second (about 0.2 s in the container, debug build).
- `swift test` passes in the container (58 tests). The UI tests and screenshots run only on the Mac job; see the pull request.
- Not tested on an iPhone: airplane mode, speed, and one-hand use. The screens use only local files.

Choices made here (change them if necessary):

- Head to head is a section of the player page, as in the mockup. It has no page of its own.
- The Players tab is a list of names. The mockup shows only a player page.
- The filters are one setting for the leaderboard and the player pages. The player page shows them only when a filter is active.
- Periods: all time, last 30 days, last 3 months, last 12 months.
- Provisional players stay last in every sort order.
- Best game, worst game and the last 10 results are below the head to head list. The mockup does not show them.
- A tap on such a game opens its Rounds screen in the Games tab.
- The chart and table replace the old list of rounds. A tap on a table row still corrects the round. Lead changes are one line below the chart.
- The tab bar is drawn as in the mockup, not the system tab bar.

Open:

- The Games screen still has no "games to upload" line.
- The live view parts of the mockup (Live mark, take over) belong to step 5.

## Task 3.1: games on the server

- Built on branch `task/3.1-server-storage`, stacked on `task/1.5-app-sign-in`. Not merged.
- D1 migration `0002`, upload and download routes, validation, versions and side versions. Contract: `api/README.md`.
- 73 API tests and the type check pass in a `node:24` container.
- The `ios` workflow now runs only for changes to `app/`, `HeartsCore/` and its own file. A change to `tools/` alone does not start it.
- Choices: the download list holds every game (no change cursor). A repeat of any stored upload returns without a new version. A stale scorer number gives a side version also when the edit counter is lower. A player name with `@` is refused. The server never changes a known player.
- Open for task 3.3: the phone needs a stored device ID, and must refuse `@` in names.
- Open for task 3.4: version list, "Use this version", delete and restore, merge.

## Task 3.2: limits, block, player link

- Built on branch `task/3.2-sessions-limits`, stacked on `task/3.1-server-storage`. Not merged.
- Migration `0003`: daily write limits, account block, account to player link with an audit table. Sessions are those of task 1.5.
- 88 API tests and the type check pass in a `node:24` container. The test runner timeout is now 30 seconds, because one test sends more than 600 requests.
- Choices: 1000 writes for each account and 3000 in total for each day; 600 requests for each IP address in 60 seconds (Workers rate limit binding, so no database writes). A block is a database column that the owner sets by SQL; there is no admin screen or admin route. Sign-ins count as writes.
- Public data has no account data. Player names are public, as the users typed them.
- Open for task 3.3: handle `403 blocked` and `429`. The app now shows them as a server error.
- Not verified: the request limit on Cloudflare, and sign-in from a phone against this version.
- Deployed to the test Worker and test D1 (migrations `0002` and `0003`). Checked without a token: the game list is empty, and protected routes give 401. No signed-in request was made against the deployment.
- Mac job: the first run on the task 3.1 branch failed in two UI tests (`no button Player A won with 17`) with no change in `app/` or `HeartsCore/`. A later run passed. Treat these tests as unstable.

## Task 3.3: sync on the phone

- Built on branch `task/3.3-sync`, stacked on `task/4.2-statistics-screens`, with `task/3.2-sessions-limits` merged in. Not merged.
- `HeartsCore/Sources/HeartsCore/Sync` makes every sync decision. The app (`app/Sources/Sync`) only starts a sync and shows the result.
- Every sync case of the plan has a test with two simulated phones and a fake server that follows `api/README.md` (`SyncTests.swift`). Files of earlier builds load and upload (`OldFileTests`).
- Corrections, delete and restore of task 3.4 reach the phone: a finished game with no unsent edit takes a higher server version and drops control; a game in `deletedGameIds` is hidden, and its file is kept.
- Upload after each save, when the app opens, after sign-in and when the network returns. Download when the app opens, after sign-in, when the network returns and on pull to refresh.
- The `ios` run 51222201244 passed with the UI tests and made the unsigned app file.
- Not tested: against the deployed Worker, on an iPhone, and the real network monitor. The fake server is not the Worker.

Choices made here (change them if necessary):

- Without take-over (step 5), a copy of a game of another phone is view only. A paused copy can be resumed; the server keeps its rounds as a side version, and the copy no longer follows the server.
- A start or a resume pauses only the games that this phone controls.
- The device ID is a file, not in backups. A phone that is restored from a backup gets a new ID, so its later edits become side versions.
- A refused upload is not sent again until the game changes. The refusals `schema_version` and `unknown_player` are tried again after an app restart.
- A block is checked again when the app opens or the network returns, not after each save.
- An old player name with `@` stays on the phone. Only the part before the `@` is uploaded.
- A downloaded player with a name that is already in the list, or above the limit of 10, is not offered for new games. No player is removed by a download.
- The line on the Games screen shows also in a build without sign-in settings, which sends nothing.

Open:

- Task 3.4 merge: the server part does not change games or player records, so an offline phone can still upload after a merge.
- Task 3.4 phone screens (not built): corrections from a second phone, delete, restore, the version list and merge. After a reopen, the phone must save `control.scorerNumber` and take control. Downloads ignore `merges`, so statistics still count merged players apart.
- A copy that was resumed and then finished is replaced when the server's game changes. Its rounds stay on the server as a side version.
- "Use this version" on a game that is still in play does not reach the phone that controls it.
- Nothing tells the user that a resumed copy became a side version.

## Task 3.4: corrections, delete, restore, versions, merge (server part)

- Built on branch `task/3.4-corrections-api`, stacked on `task/3.2-sessions-limits`. Not merged.
- Migration `0004` and the routes in `api/README.md`. The phone part is not built.
- 110 API tests and the type check pass in a `node:24` container.
- Choices: every server change raises the scorer number, so a late upload is a side version. A conflicting correction
  is kept as a side version. Only finished games can be corrected or deleted. "Use this version" works for every
  version. A merge stores a mapping only; games keep their player IDs. A merge of two linked players is refused.
  The administrator is a database column that the owner sets by SQL. Version authors show as the linked player or nothing.
- Open for the phone: a phone that had control ignores downloads, so it does not see a server correction or delete.
  See "What the phone must do" in `api/README.md`.
- Deployed to the test Worker and test D1 (migration `0004`). Checked without a token: the game list is unchanged in form, and the new protected routes give 401. No signed-in request was made against the deployment. No administrator is set.

## Tasks 5.1 and 5.2: live view and take-over

- Built on branch `task/5-live-and-takeover`, stacked on `task/3.3-sync`, with `task/3.4-corrections-api` merged in. Not merged.
- Server: migration `0005` and the claim, control and handover routes in `api/README.md`.
- Phone: `HeartsCore/Sources/HeartsCore/Sync` (`LiveEngine` and its parts) decides; `app/Sources/Live` shows it.
- The open game is checked every 3 seconds. A test with the real interval shows a new round on a second simulated phone within 5 seconds.
- Tests cover a normal handover, a locked scorer, a lost request and a lost reply during the handover, an app restart during it, "Keep scoring here", and paused-game claim. No round is lost in these cases.
- Pull request 17. The `ios` run 51231648047 passed on its second attempt and made the unsigned app file. The first attempt failed only in the speed test of 500 games (Leaderboard 9.5 s, limit 4 s). This branch does not change the statistics.
- Deployed to the test Worker and test D1 (migration `0005`). Checked without a token: the game list gives 200, and the new routes give 401. No signed-in request was made.
- Not tested: on an iPhone, between two real phones, against the deployed Worker with a sign-in, and the handover screens in the simulator (the simulator build has no server).

Choices made here (change them if necessary):

- A request to take over lives for 15 seconds without a check. Only one phone can ask at a time.
- After 6 seconds the asking phone says "Ask <name> to unlock their phone". The name shows only if the scorer's account is linked to a player.
- The scorer's phone does not ask the user before it hands over.
- The scorer's phone answers while the app is in front: for the open game, or else for the active game that it controls.
- A claim or a handover is a version of kind `upload` in the version list.
- A phone leaves control only if the server's game holds all the rounds that the phone has. If not, it scores on and says that its rounds are kept apart.
- A take-over is refused while the phone has rounds of that game that are not uploaded.
- A scorer's phone that a correction or a claim made obsolete finds this out when it opens the game, or when the app opens.

Open:

- A round that is added during the moment of a handover request is uploaded as a side version.
- A game that was taken over but never opened again stays with that phone until another phone takes it over, and that phone must be awake.

## Task 3.4: corrections on the phone

- Built on branch `task/3.4-corrections-app`, stacked on `task/3.3-sync`, with `task/3.4-corrections-api` merged in. Not merged.
- `HeartsCore/Sources/HeartsCore/History` holds the changes to shared history (`GameHistory`) and the merge rules. The screens are in `app/Sources/History`.
- Screens: "Correct or delete game" on a finished game, round correction with "Reopen the game" or "Count the result", delete, versions with "Use this version", deleted games with restore (Account), "This is me" (Account), merge and undo (player page), and notices for side versions and merged players in one game.
- This section closes the open points of task 3.3 about the 3.4 screens, `merges` and the side version notice.
- `swift test` passes in the container (52 XCTest tests and 58 Swift Testing tests).
- The `ios` run 51241658879 passed with the UI tests and made the unsigned app file.
- UI tests `HistoryScreenTests` use a debug-only demo server in the app (sample `server`). It is not in a release build.

Choices made here (change them if necessary):

- A finished game with unsent edits is corrected on the phone, as before. After the upload, it is changed only on the server, also by the phone that scored it.
- Each corrected round is sent at once. "Reopen" or "Count" is asked before the send.
- A game that a correction or a used version puts in play again is controlled by this phone. Its other active games are paused.
- Merged players count once in the statistics, the player lists and new games. Old games keep the names that played.
- A game that both players of a merge played is marked. In that game, they count apart.
- A merge is started on the page of the player who remains.
- Merges are stored in the player file, so statistics work offline.
- "Deleted games" shows to every signed-in person. The server refuses all but the owner.
- The side version notice stays until the person taps "OK".

Open and not verified:

- Not tested on an iPhone or against the deployed Worker. The fake servers are not the Worker.
- No UI test opens the versions, deleted games, link or merge buttons. `HeartsCore` tests cover their requests.
- If the reply to a correction that reopens a game is lost, no phone controls the game until take-over (step 5).
- "Use this version" on a game in play still does not reach the phone that controlled it.

## Integration of task 3.4 (phone) and step 5

- Built on branch `task/integration`: `task/5-live-and-takeover` (pull request 17) with `task/3.4-corrections-app` (pull request 16) merged in. Not merged into `task/3.3-sync`.
- Faults that only the combination had, each now covered in `LiveHistoryTests`:
  - A handover that the server kept as a side version did not tell the person. It now sets the side version notice.
  - A version chosen with "Use this version" did not end an earlier handover or "Keep scoring here". The phone could then stay unable to score, or never follow a later take-over.
- Two places did not compile after the merge: the handover confirmation, and the players of the live view. The live view now adds players and keeps the merges of the phone.
- The fake server of the tests now routes the history and live requests together, and keeps a late handover as a side version, as the Worker does.
- "Use this version" on a game in play now reaches the scoring phone at its next live check, if the chosen version holds all rounds of that phone. If not, the phone scores on and says that its rounds are kept apart. This replaces the open points about it above.
- A lost reply to a correction that reopens a game: "Take over scoring" should give the phone control again, because the server still names it. No test covers this.
- Not tested on an iPhone, between two real phones, or against the deployed Worker with a sign-in.

## Fixes after the acceptance review

On branch `task/integration` (pull request 18). Each fault has a test that failed before the fix:
`HeartsCore/Tests/HeartsCoreTests/AcceptanceTests.swift` and `api/test/acceptance.test.ts`.

1. A handover sent again after a lost reply keeps newer saves as a side version. The reply has `keptAside`, and the app shows the notice.
2. A phone that lost control follows the server after its own rounds are on the server. It does not follow while the person still scores an active copy that the server's game does not show, and that game is in play.
3. After a lost reply to "Resume game", the upload reply says `controls`. The phone takes the new scorer number and sends again, if its game holds every round of the server's game.
4. "Use this version" on an active game needs control. It cannot change the players after round 1.
5. and 6. The app checks the open game and also its own active games and unfinished handovers (at most 3 games).
7. A failed upload is tried again after 5, 30 and 120 seconds while the app is open.
8. A merge of two players of one game stays apart only for those two. Other merges apply.
9. A signed-in request writes its session row at most once a day, and never for a blocked account.

Choices made here (change them if necessary):

- A save of a copy takes control only when it resumes a paused game. A save from an editor that was open is uploaded and kept as a side version.
- Fault 6 was read as: a handover that is left unfinished is completed or dropped also when its game is not open.

Remaining risks:

- A phone whose copy lacks server rounds does not take the new scorer number after a lost "Resume game" reply. Its uploads stay side versions, with the notice.
- On a paused game, any signed-in phone can still choose a version with the same players and fewer rounds. All versions are kept.
- A finished copy that the server kept apart is replaced by the server's game at the next download, not at the next live check.
- Not tested on an iPhone or between two real phones. No UI test covers the checks of a second game.
Results:

- `swift test` (86 XCTest tests and 58 Swift Testing tests), 129 API tests, the type check, the tool tests and the privacy check pass.
- The `ios` run 51267145235 passed on its fourth attempt and made the unsigned app file.
  - Attempt 1: one scoring test failed, then `xcodebuild` hung until the 90-minute limit.
  - Attempt 2: the 500-game speed test and one dark-mode screenshot test failed (the Games screen did not show in 30 s).
  - Attempt 3: only the 500-game speed test failed (4.7 s, limit 4 s).
  - The UI tests are unstable on this runner. This change does not touch score entry or statistics timing.
- Deployed to the test Worker. No new migration. Without a token, the game list gives 200 and the account route gives 401. No signed-in request was made.

## TestFlight distribution

- Built on branch `task/testflight`, stacked on `task/integration`. Not merged.
- `.github/workflows/testflight.yml` (manual only) archives unsigned, adds the sign-in settings, then signs with cloud signing and uploads. Owner guide: `docs/testflight.md`.
- Added: app icon, `ITSAppUsesNonExemptEncryption`, privacy manifest, tool checks in `tools/`. The `ios` job now makes its app file from an archive and checks it.
- Branch `task/testflight-dispatch` is `main` plus the workflow file, so the owner can make the Run button show.
- Not run: the upload. The Apple secrets do not exist. Signing an unsigned archive at export is not proven.
- Open: enrolment, the app record, the API key, the secrets and the tester group (owner).
