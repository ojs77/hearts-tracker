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

The reply is `{"result", "game"}`, and for a side version also `"versionId"`. A side version from the phone that
has control also has `"controls": true`: only its scorer number is old, for example after a lost reply to a claim.
The phone then takes the `scorerNumber` and sends again, if its game holds every round of the current game.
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

## Changes to a finished game (signed in)

Task 3.4. These need a connection. `version` in a request is the game version that the person sees.

| Request | Who | Reply |
| --- | --- | --- |
| `POST /v1/games/{gameId}/corrections` with `{"version", "schemaVersion", "game", "deviceId"?}` | anyone | `200 {"result": "corrected", "game", "control"?}` |
| `POST /v1/games/{gameId}/delete` with `{"version"}` | anyone | `200 {"result": "deleted", "game"}` |
| `POST /v1/games/{gameId}/restore` with `{}` | owner | `200 {"result": "restored", "game"}` |
| `GET /v1/deleted-games` | owner | `200 {"games": [...]}` |
| `GET /v1/games/{gameId}/versions` | anyone | `200 {"version", "deleted", "canRestore", "versions": [...]}` |
| `POST /v1/games/{gameId}/versions/{versionId}/use` with `{"version", "deviceId"?}` | anyone | `200 {"result": "used", "game", "control"?}` |

`game` in a reply is a public game: `{"id", "version", "schemaVersion", "game"}`.
The same request sent again is harmless. It gives `"result": "unchanged"`, or the same conflict.

- **Correction:** `game` is the whole corrected game, with the limits of an upload. The players cannot change when a round exists.
- **Conflict:** when `version` is not current, the reply is `409 {"error": "version_conflict", "game", ...}`.
  A correction is then kept as a side version, and the reply also has its `versionId`. Show the new version. The person
  repeats the change, or selects "Use this version". Delete and use keep nothing on a conflict.
- **Delete and correction** need a finished game (`finished`, `endedCounted` or `endedNoResult`).
- **Use this version** works for every version in the list, side or earlier. A deleted game must be restored first.
  For an `active` game, only the phone that controls it can ask (`409 not_controller`): take over first.
  The players cannot change when a round exists (`422 players_fixed`).
- **Game in play again:** a correction or a used version can give an `active` or `paused` game (reopen).
  Then `deviceId` is required, and that phone gets control: `control` is `{"scorerNumber", "editCounter"}`.
  Save the `scorerNumber`, and upload with a higher edit counter.

Every change makes a new version and raises the scorer number. So a later upload from the phone that had control
is a `sideVersion`, and it cannot overwrite the change. An upload reply for a deleted game also has `"deleted": true`.

A version is `{"id", "number", "kind", "side", "current", "createdAt", "author", "schemaVersion", "game"}`, newest first.
`kind` is `upload`, `correction`, `delete`, `restore` or `use`. `author` is `{"playerId", "you"}`:
the player that the author links to now, or `null`. It never has an account name or ID.

## Player merge (signed in)

| Request | Reply |
| --- | --- |
| `POST /v1/merges` with `{"from": "playerId", "into": "playerId"}` | `201 {"result": "merged", "merge"}`, or `200` with `"unchanged"` for a repeat |
| `POST /v1/merges/{mergeId}/undo` with `{}` | `200 {"result": "undone" or "unchanged", "merge"}` |

`merge` is `{"id", "from", "into"}`. A merge says that `from` counts as `into`. **Games and player records do not change.**
Uploads with a merged player are accepted as before.

- Both players must be on the server and not merged. `into` can have other players merged into it.
- The account link of `from` moves to `into`. It is refused when both players have an account. Undo moves the link back,
  unless the account changed it after the merge.
- A merge cannot be undone while its `into` player is merged: undo the later merge first.
- When both players are in one game, the phone marks the game and offers to undo the merge.

## What downloads add

- `GET /v1/games` and `GET /v1/games/{gameId}` have `merges`, a list of `merge`, only when it is not empty.
  `into` is always a player that is not merged, so a chain needs no work. The list is complete: a merge that
  is not in it does not apply.
- `GET /v1/games` has `deletedGameIds` only when it is not empty. These games are not in `games`,
  and `GET /v1/games/{gameId}` gives `404` for them.

## What the phone must do (not built)

The sync rule "a download never changes a game that this phone controls" hides server changes from the phone
that had control. For a finished game with no unsent edit, the phone must apply a higher version and drop its control.
It must also remove, or hide, a game in `deletedGameIds` when it has no unsent edit.
Do not copy `scorerNumber` from the reply to an upload into the game file.

## Claim and take-over (signed in)

One phone scores a game. Another phone asks for it with these routes.

| Request | Reply |
| --- | --- |
| `POST /v1/games/{gameId}/claim` with `{"deviceId"}` | `200 {"result": "granted", "game", "control"}` or `{"result": "waiting", "game", "claim": {"id"}}` |
| `GET /v1/games/{gameId}/control?deviceId=...` | `200 {"controls", "status", "version", "scorer": {"playerId"}, "claim"}` |
| `DELETE /v1/games/{gameId}/claim?deviceId=...` | `200 {"result": "cancelled" or "unchanged"}` |
| `POST /v1/games/{gameId}/handover` with an upload body and `claimId` | `200 {"result": "handedOver", "game"}`, or an upload reply with `"sideVersion"` |

- **Paused game:** a claim gives it at once. **Active game:** the claim waits for the scoring phone.
- `control` is `{"scorerNumber", "editCounter"}`. Only the reply to a claim has it. A repeat of the claim gives it again.
- `claim` in a control reply is `null` or `{"id", "playerId", "yours"}`: the request that waits.
- A request lives for 15 seconds. The asking phone keeps it alive with `GET .../control`. Another phone gets
  `409 claim_pending` while it lives. A cancelled or old request cannot take the game.
- **Scoring phone:** check `control` every 3 seconds. When `claim` is there, send the whole game to `handover`
  with its `claimId`. The server saves the game and passes control in one batch.
- A repeat of a handover gives `handedOver` again. When it holds something that the first send did not, the server
  keeps it as a side version and the reply has `"keptAside": true`. A phone that lost control gets `sideVersion`,
  so nothing is lost.
- `scorer.playerId` is the player of the scoring account, or `null`. It is not public.
- Each change of control makes a new version and raises the scorer number.
- `GET` and `DELETE` are not writes. `claim` and `handover` count as writes.

| Status | `error` | When |
| --- | --- | --- |
| 409 | `claim_pending` | Another phone asks for the game now. |
| 409 | `no_claim` | The request is gone. Keep scoring and upload as usual. |
| 409 | `not_in_play` | The game is over. |

## Refusals

| Status | `error` | When |
| --- | --- | --- |
| 401 | `unauthorized` | No valid session. Sign in again. |
| 403 | `blocked` | The owner blocked the account. Downloads still work without a token. |
| 409 | `player_taken` | Another account has this player. |
| 409 | `player_merged` | The player is merged into another player. |
| 409 | `both_linked` | Both players of the merge have an account. |
| 409 | `later_merge` | Undo the later merge first. |
| 409 | `version_conflict` | The game changed. `game` is the current game. |
| 409 | `not_finished` | The game is in play. |
| 409 | `not_controller` | Another phone scores this active game. |
| 409 | `deleted` | The game is deleted. Restore it first. |
| 403 | `not_admin` | Only the owner can do this. |
| 422 | `invalid_request` | A link, merge or change request has a missing or wrong field. |
| 429 | `write_limit` | The daily write limit is used. `retry-after` gives the seconds to midnight UTC. |
| 429 | `too_many_requests` | Too many requests from this IP address. Wait for `retry-after` seconds. |
| 404 | `not_found` | No such address, game, version or merge. |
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

A signed-in request also extends the idle time of its session, at most once a day and never for a blocked account.
A write is a sign-in, an upload, a link, an unlink, or a `POST` of task 3.4, also when it changes nothing or is refused.
The IP limit counts all requests. Cloudflare applies it for each location, so it is approximate.

To block an account, the owner runs these statements:

```
npx wrangler d1 execute hearts-tracker-test --remote -c wrangler.local.jsonc --command "SELECT id, display_name FROM accounts"
npx wrangler d1 execute hearts-tracker-test --remote -c wrangler.local.jsonc --command "UPDATE accounts SET blocked_at_ms = unixepoch() * 1000 WHERE id = '<account id>'"
```

Set `blocked_at_ms = NULL` to remove the block. The output of the first statement is private.

To make the owner's account the administrator, run this once for each database:

```
npx wrangler d1 execute hearts-tracker-test --remote -c wrangler.local.jsonc --command "UPDATE accounts SET is_admin = 1 WHERE id = '<account id>'"
```
