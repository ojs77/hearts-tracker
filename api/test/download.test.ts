import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, PHONE_A, players, round, upload, type Upload } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

let scorer: SignedIn;

beforeEach(async () => {
  await freshServer();
  scorer = await signedIn();
});

afterEach(() => vi.restoreAllMocks());

const put = (body: Upload) => send('PUT', `/v1/games/${body.game.id}`, scorer, body);
const get = async (path: string) => (await send('GET', path, null)).json();

const later = game({
  id: '22222222-0000-4000-8000-000000000000',
  startedAt: '2026-12-23T19:00:00Z',
  updatedAt: '2026-12-23T19:00:00Z',
  rounds: [round(1)],
});

describe('download without an account', () => {
  it('lists every game, newest first, with the players', async () => {
    await put(upload());
    await put(upload({ game: later }));

    expect(await get('/v1/games')).toEqual({
      games: [
        { id: later.id, version: 1, schemaVersion: 1, game: later },
        { id: game().id, version: 1, schemaVersion: 1, game: game() },
      ],
      players: players(),
    });
  });

  it('gives one game with its players, for the live view', async () => {
    await put(upload({ players: players(5) }));
    await put(upload({ editCounter: 2, game: game({ rounds: [round(1)] }) }));

    expect(await get(`/v1/games/${game().id.toLowerCase()}`)).toEqual({
      game: { id: game().id, version: 2, schemaVersion: 1, game: game({ rounds: [round(1)] }) },
      players: players(),
    });
  });

  it('never gives the scorer number, the phone or the author', async () => {
    await put(upload());

    const text = JSON.stringify([await get('/v1/games'), await get(`/v1/games/${game().id}`)]);

    for (const secret of ['scorerNumber', 'editCounter', PHONE_A, scorer.account.id, 'Test Player']) {
      expect(text).not.toContain(secret);
    }
  });

  it('gives only the fields that HeartsCore writes', async () => {
    await put(upload({ game: { ...game(), note: 'extra' } as any }));

    expect(await get(`/v1/games/${game().id}`)).toMatchObject({ game: { game: game() } });
    expect(JSON.stringify(await get('/v1/games'))).not.toContain('extra');
  });

  it('answers 404 for a game that it does not have', async () => {
    expect((await send('GET', `/v1/games/${game().id}`, null)).status).toBe(404);
  });
});
