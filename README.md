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

The API tests run in their own Node container:

```
docker run --rm -v "${PWD}/api:/work" -v hearts-tracker-node-modules:/work/node_modules -w /work node:24 sh -c "npm ci && npm run typecheck && npm test"
```

## Sign-in on the phone

The Account screen signs in with Google and sends the ID token to the API. Scoring works without it.

Set two repository secrets. The Mac job puts them into the unsigned app file:

- `GOOGLE_IOS_CLIENT_ID`: the iOS OAuth client ID, the same value as the Worker's `GOOGLE_CLIENT_ID`.
- `API_BASE_URL`: the `https` address of the deployed API.

Without both secrets, the screen says that sign-in is not set up. The app file holds both values,
and signed-in GitHub users can download the files of a public repository's workflow runs.

## API

A Cloudflare Worker and D1 database in `api/`. This is the test deployment.

| Request | Reply |
| --- | --- |
| `POST /v1/session` with `{"idToken": "..."}` | `201` with `sessionToken` and `account` |
| `GET /v1/account` with `Authorization: Bearer <sessionToken>` | `200` with `account` |

A refused request gets `401`. An account is a provider and its subject. The email
address is never stored or returned. Rate limits and account blocking do not exist yet.

### Deploy the test API

Only the owner does this. Create a Cloudflare API token that can edit Workers scripts
and D1, and set it as `CLOUDFLARE_API_TOKEN` in your shell. From the repository root:

```
docker run --rm -it -e CLOUDFLARE_API_TOKEN -v "${PWD}/api:/work" -v hearts-tracker-node-modules:/work/node_modules -w /work node:24 bash
npm ci
npx wrangler d1 create hearts-tracker-test
cp wrangler.jsonc wrangler.local.jsonc
```

Put the new database ID in `wrangler.local.jsonc`. Git ignores this file. Then:

```
npx wrangler d1 migrations apply hearts-tracker-test --remote -c wrangler.local.jsonc
npx wrangler deploy -c wrangler.local.jsonc
npx wrangler secret put GOOGLE_CLIENT_ID -c wrangler.local.jsonc
```

The last command asks for the iOS OAuth client ID. Sign-in fails until it is set.

Check the repository before a push:

```
docker run --rm -e BLOCKED_NAMES -v "${PWD}:/repo" -w /repo/tools hearts-tracker-dev python3 -m privacy_check ..
```

In a Git worktree, mount the main checkout instead, so that Git can read the history.
