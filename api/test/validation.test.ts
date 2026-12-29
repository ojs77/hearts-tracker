import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, playerId, players, round, upload } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

let scorer: SignedIn;

beforeEach(async () => {
  await freshServer();
  scorer = await signedIn();
});

afterEach(() => vi.restoreAllMocks());

const put = (body: unknown, id: string = game().id) => send('PUT', `/v1/games/${id}`, scorer, body);

async function storedCount(): Promise<number> {
  const row = await env.DB
    .prepare('SELECT (SELECT COUNT(*) FROM games) + (SELECT COUNT(*) FROM game_versions) + (SELECT COUNT(*) FROM players) AS n')
    .first<{ n: number }>();
  return row!.n;
}

const withRound = (change: object) => upload({ game: game({ rounds: [{ ...round(1), ...change }] }) });
const withGame = (change: object) => upload({ game: { ...game(), ...change } });
const seats = (...numbers: number[]) => numbers.map(playerId);
const stranger = '99999999-0000-4000-8000-000000000000';

const manyRounds = Array.from({ length: 501 }, (_, index) => round(index + 1));

const refused: [string, unknown, string][] = [
  ['3 players', withGame({ players: seats(0, 1, 2) }), 'player_count'],
  ['7 players', upload({ players: players(7), game: game({ players: seats(0, 1, 2, 3, 4, 5, 6) }) }), 'player_count'],
  ['the same player twice', withGame({ players: seats(0, 1, 2, 2) }), 'players'],
  ['an unknown player', withGame({ players: [...seats(0, 1, 2), stranger] }), 'unknown_player'],
  ['a target of 0', withGame({ rules: { target: 0 } }), 'target'],
  ['a target of 1001', withGame({ rules: { target: 1001 } }), 'target'],
  ['an unknown status', withGame({ status: 'waiting' }), 'status'],
  ['a start time that is not a time', withGame({ startedAt: 'yesterday' }), 'time'],
  ['a time with fractions of a second', withGame({ updatedAt: '2026-12-22T19:00:00.5Z' }), 'time'],
  ['an impossible end time', withGame({ endedAt: '2026-02-30T19:00:00Z' }), 'time'],
  ['more than 500 rounds', withGame({ rounds: manyRounds }), 'round_count'],
  ['two rounds with one ID', withGame({ rounds: [round(1), round(1)] }), 'duplicate_round'],
  ['a round ID that is not a UUID', withRound({ id: 'first' }), 'round'],
  ['14 hearts for one player', withRound({ hearts: { [playerId(0)]: 14 } }), 'hearts'],
  ['negative hearts', withRound({ hearts: { [playerId(0)]: 14, [playerId(1)]: -1 } }), 'hearts'],
  ['part of a heart', withRound({ hearts: { [playerId(0)]: 12.5, [playerId(1)]: 0.5 } }), 'hearts'],
  ['12 hearts in total', withRound({ hearts: { [playerId(0)]: 12 } }), 'hearts'],
  ['14 hearts in total', withRound({ hearts: { [playerId(0)]: 13, [playerId(1)]: 1 } }), 'hearts'],
  ['hearts for a player who is not playing', withRound({ hearts: { [stranger]: 13 } }), 'hearts'],
  ['a Queen holder who is not playing', withRound({ queenHolder: stranger }), 'queen_holder'],
  ['no Queen holder', withRound({ queenHolder: undefined }), 'queen_holder'],
  ['an empty player name', upload({ players: [{ ...players()[0], name: '  ' }, ...players().slice(1)] }), 'player_name'],
  ['a name of 21 characters', upload({ players: [{ ...players()[0], name: 'a'.repeat(21) }, ...players().slice(1)] }), 'player_name'],
  ['an email address as a name', upload({ players: [{ ...players()[0], name: 'a@b.invalid' }, ...players().slice(1)] }), 'player_name'],
  ['a player record without an ID', upload({ players: [{ name: 'North', isRegular: true } as any] }), 'player_record'],
  ['a newer schema', upload({ schemaVersion: 2 }), 'schema_version'],
  ['no device ID', upload({ deviceId: '' }), 'device_id'],
  ['a negative scorer number', upload({ scorerNumber: -1 }), 'scorer_number'],
  ['an edit counter that is not a whole number', upload({ editCounter: 1.5 }), 'edit_counter'],
  ['a game ID that is not a UUID', withGame({ id: 'game-1' }), 'game_id'],
  ['no game', { ...upload(), game: undefined }, 'game'],
  ['text that is not JSON', 'not json', 'body'],
];

describe('a game that is not possible', () => {
  it.each(refused)('is refused and nothing is saved: %s', async (_case, body, reason) => {
    const response = await put(body);

    expect(response.status).toBe(422);
    expect(await response.json()).toEqual({ error: 'invalid_game', reason });
    expect(await storedCount()).toBe(0);
  });

  it('is refused when the address names another game', async () => {
    const response = await put(upload(), '00000000-0000-4000-8000-00000000abcd');

    expect(await response.json()).toEqual({ error: 'invalid_game', reason: 'game_id' });
  });

  it('is refused when the upload is too large', async () => {
    const response = await put({ ...upload(), padding: 'x'.repeat(300_000) });

    expect(response.status).toBe(413);
    expect(await storedCount()).toBe(0);
  });
});

describe('players after round 1', () => {
  const changed = () =>
    upload({ editCounter: 2, players: players(5), game: game({ players: seats(0, 1, 2, 3, 4), rounds: [round(1)] }) });

  it('cannot change', async () => {
    await put(upload({ game: game({ rounds: [round(1)] }) }));

    const response = await put(changed());

    expect(response.status).toBe(422);
    expect(await response.json()).toEqual({ error: 'invalid_game', reason: 'players_fixed' });
  });

  it('can change before the first round', async () => {
    await put(upload());

    expect((await put(changed())).status).toBe(200);
  });
});

describe('a game that HeartsCore accepts', () => {
  it.each([
    ['6 players', upload({ players: players(6), game: game({ players: seats(0, 1, 2, 3, 4, 5) }) })],
    ['a moon', withRound({ hearts: { [playerId(1)]: 13 } })],
    ['zeros for the other players', withRound({ hearts: Object.fromEntries(seats(0, 1, 2, 3).map((id, i) => [id, i ? 0 : 13])) })],
    ['500 rounds', withGame({ rounds: manyRounds.slice(1) })],
    ['an ended game', withGame({ status: 'endedNoResult', endedAt: '2026-12-22T20:00:00Z' })],
    ['a name of 20 characters with accents', upload({ players: [{ ...players()[0], name: 'é'.repeat(20) }, ...players().slice(1)] })],
  ])('is saved: %s', async (_case, body) => {
    expect((await put(body)).status).toBe(201);
  });

  it('can name players that the server already knows without sending them', async () => {
    await put(upload());
    const next = game({ id: '22222222-0000-4000-8000-000000000000' });

    expect((await put(upload({ game: next, players: [] }), next.id)).status).toBe(201);
  });
});
