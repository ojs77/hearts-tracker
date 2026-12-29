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
- Not verified: the request limit on Cloudflare, and sign-in from a phone against this version.- Deployed to the test Worker and test D1 (migrations `0002` and `0003`). Checked without a token: the game list is empty, and protected routes give 401. No signed-in request was made against the deployment.
- Mac job: the first run on the task 3.1 branch failed in two UI tests (`no button Player A won with 17`) with no change in `app/` or `HeartsCore/`. A later run passed. Treat these tests as unstable.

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
