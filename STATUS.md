# Status

The plan and design are in the owner's local `plans` folder (`2026-12-22-hearts-tracker.md`). They are not public.

## Task 1.1: repository, Swift container, Linux test job, privacy check

- Complete on branch `task/1.1-repo-and-checks` (pull request 1, not merged).
- CI passed on push. A planted fake key on a temporary branch made CI fail; the branch is deleted.
- Open: add the other players' names to the `BLOCKED_NAMES` secret.
- Next: task 1.2.

## Task 1.2: app shell and cloud Mac job

- Complete on branch `task/1.2-app-and-mac-job`. CI passes and gives an unsigned app file and light and dark screenshots.
- Temporary: the job uses `macos-26-intel` (Xcode 26, 60-minute limit) because arm64 Mac runners had no capacity on 2026-12-22. Change back to `xcode-27` when runners are available. Intel runners end in 2027.
