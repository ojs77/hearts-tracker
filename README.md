# Hearts Tracker

An iPhone app that tracks and analyses in-person Hearts games.

## Public repository

Never commit keys, real names, email addresses, or game data. CI checks every file
and the full history. The blocked names are in the `BLOCKED_NAMES` repository secret,
one name per line.

## Develop

All tests run in one container:

```
docker build -t hearts-tracker-dev .
docker run --rm -v "${PWD}:/repo" -w /repo/tools hearts-tracker-dev python3 -m unittest discover -s tests
docker run --rm -v "${PWD}:/repo" -w /repo/HeartsCore hearts-tracker-dev swift test --scratch-path /tmp/build
```

Check the repository before a push:

```
docker run --rm -e BLOCKED_NAMES -v "${PWD}:/repo" -w /repo/tools hearts-tracker-dev python3 -m privacy_check ..
```

In a Git worktree, mount the main checkout instead, so that Git can read the history.
