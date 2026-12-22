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
