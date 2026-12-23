# API contract

A Cloudflare Worker and D1 database. All bodies are JSON. Every reply has `cache-control: no-store`.

A signed-in request has `Authorization: Bearer <sessionToken>`.

## Sign-in

| Request | Reply |
| --- | --- |
| `POST /v1/session` with `{"idToken": "..."}` | `201 {"sessionToken", "account"}` |
| `GET /v1/account` (signed in) | `200 {"account"}` |

`account` is `{"id", "provider", "displayName", "playerId"}`. Only the person who signed in sees it.
`playerId` is `null` until the account is linked to a player.

## "This is me" (signed in)

| Request | Reply |
| --- | --- |
| `PUT /v1/account/player` with `{"playerId": "..."}` | `200 {"account"}` |
| `DELETE /v1/account/player` | `200 {"account"}` |

The player must be on the server, so upload a game with the player first. A player has at most one account.
A new link replaces the earlier link of the account. Every change is recorded. Public data does not show links.

## Upload a game (signed in)

`PUT /v1/games/{gameId}`

```json
{
  "deviceId": "8 to 64 letters, digits or hyphens",
  "scorerNumber": 0,
  "editCounter": 3,
  "schemaVersion": 1,
  "game": { },
  "players": [{ "id": "...", "name": "...", "isRegular": true }]
}
```

- `game` is the `game` object of a `HeartsCore` game file, unchanged.
- `scorerNumber`, `editCounter` and `schemaVersion` are the values of the same game file.
- `deviceId` is a random ID that the phone makes once and keeps.
- `players` holds any player that the server may not know. The server never changes a player that it knows.
- The player records and the game are saved together or not at all.
- The body is at most 256 KiB.

The reply is `{"result", "game"}`, and for a side version also `"versionId"`.
`game` is the **current** game on the server: `{"id", "version", "schemaVersion", "scorerNumber", "editCounter", "game"}`.

| `result` | Status | Meaning |
| --- | --- | --- |
| `created` | 201 | The game is new. This phone controls it. |
| `accepted` | 200 | This phone controls the game, its scorer number is current, and its edit counter is higher. |
| `unchanged` | 200 | A repeat, or an equal or lower edit counter from the controlling phone. Nothing changed. |
| `sideVersion` | 200 | Anything else. The upload is kept, and the current game did not change. |

After each of these, the server has the upload: the phone can mark the edit counter that it sent as confirmed.
After `sideVersion`, `game` is not the game that the phone sent. A later download must not overwrite unsent edits.

A lost reply is harmless: send the same upload again. The phone must raise the edit counter for every change,
because a different game with an edit counter that was used before is not stored.

Send one upload at a time for each game.

## Download (public)

| Request | Reply |
| --- | --- |
| `GET /v1/games` | `200 {"games": [...], "players": [...]}`, newest first. All games and all players. |
| `GET /v1/games/{gameId}` | `200 {"game", "players"}`, the players of that game. `404` for an unknown game. |

A public game is `{"id", "version", "schemaVersion", "game"}`. It has no scorer number, device ID or author.
`version` only increases. It can skip numbers, because side versions use numbers too.
For the live view, compare `version` with the last one that was applied.

A player is `{"id", "name", "isRegular"}`.

## Refusals

| Status | `error` | When |
| --- | --- | --- |
| 401 | `unauthorized` | No valid session. Sign in again. |
| 403 | `blocked` | The owner blocked the account. Downloads still work without a token. |
| 409 | `player_taken` | Another account has this player. |
| 422 | `invalid_request` | The link request has no valid `playerId`. |
| 429 | `write_limit` | The daily write limit is used. `retry-after` gives the seconds to midnight UTC. |
| 429 | `too_many_requests` | Too many requests from this IP address. Wait for `retry-after` seconds. |
| 404 | `not_found` | No such address or game. |
| 413 | `too_large` | The upload is over 256 KiB. |
| 422 | `invalid_game` | The upload can never be saved as it is. `reason` says why. |

`reason` is one of: `body`, `schema_version`, `device_id`, `scorer_number`, `edit_counter`, `game`, `game_id`,
`target`, `players`, `player_count`, `status`, `time`, `round`, `round_count`, `duplicate_round`, `hearts`,
`queen_holder`, `player_record`, `player_name`, `unknown_player`, `players_fixed`.

Do not send a refused upload again without a change. Keep the game on the phone.

The server applies these limits:

- 4 to 6 different players, all known to the server or named in `players`.
- Target 1 to 1000. At most 500 rounds, each with its own UUID.
- Each round: 0 to 13 hearts for each player, 13 in total, and a Queen holder who plays.
- Times in the form `2026-01-31T19:00:00Z`.
- The controlling phone cannot change the players when the server holds a round.
- A player ID has 1 to 64 letters, digits or hyphens. A name has 1 to 20 characters.
  A name with `@` is refused, because names are public. `HeartsCore` refuses it for new players.

## Limits and block

| Limit | Value | Set by |
| --- | --- | --- |
| Writes for one account for each UTC day | 1000 | `WRITE_LIMIT_ACCOUNT` |
| Writes for all accounts for each UTC day | 3000 | `WRITE_LIMIT_TOTAL` |
| Requests for one IP address in 60 seconds | 600 | `ratelimits` in `wrangler.jsonc` |

A write is a sign-in, an upload, a link or an unlink, also when it changes nothing or is refused as invalid.
The IP limit counts all requests. Cloudflare applies it for each location, so it is approximate.

To block an account, the owner runs these statements:

```
npx wrangler d1 execute hearts-tracker-test --remote -c wrangler.local.jsonc --command "SELECT id, display_name FROM accounts"
npx wrangler d1 execute hearts-tracker-test --remote -c wrangler.local.jsonc --command "UPDATE accounts SET blocked_at_ms = unixepoch() * 1000 WHERE id = '<account id>'"
```

Set `blocked_at_ms = NULL` to remove the block. The output of the first statement is private.

## Not built yet

- Claim and take-over (step 5). Until then, control stays with the phone that created the game.
- The version list, "Use this version", corrections, delete and restore, and player merge (task 3.4).
