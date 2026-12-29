import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, PHONE_A, PHONE_B, playerId, round, upload, type Game } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

let scorer: SignedIn;
let other: SignedIn;

const finished = game({ status: 'finished', rounds: [round(1)], endedAt: '2026-12-22T20:00:00Z' });
const corrected = (holder: number): Game => ({ ...finished, rounds: [round(1, { [playerId(holder)]: 13 })] });
const path = `/v1/games/${finished.id}`;

beforeEach(async () => {
  await freshServer();
  scorer = await signedIn();
  other = await signedIn({ sub: 'subject-2' });
  await send('PUT', path, scorer, upload({ game: finished }));
});

afterEach(() => vi.restoreAllMocks());

async function ask(method: string, to: string, person: SignedIn | null, body?: unknown) {
  const response = await send(method, to, person, body);
  return { status: response.status, body: (await response.json()) as any };
}

const correct = (person: SignedIn | null, version: number, changed: Game, extra: object = {}) =>
  ask('POST', `${path}/corrections`, person, { version, schemaVersion: 1, game: changed, ...extra });
const remove = (person: SignedIn, version: number) => ask('POST', `${path}/delete`, person, { version });
const restore = (person: SignedIn) => ask('POST', `${path}/restore`, person, {});
const use = (person: SignedIn, versionId: string, version: number, extra: object = {}) =>
  ask('POST', `${path}/versions/${versionId}/use`, person, { version, ...extra });
const versions = async (person: SignedIn) => (await ask('GET', `${path}/versions`, person)).body;
const current = async () => (await ask('GET', path, null)).body.game;
const makeAdmin = (person: SignedIn) =>
  env.DB.prepare('UPDATE accounts SET is_admin = 1 WHERE id = ?').bind(person.account.id).run();

describe('a correction of a finished game', () => {
  it('by any signed-in person makes a new version', async () => {
    const reply = await correct(other, 1, corrected(2));

    expect(reply).toMatchObject({ status: 200, body: { result: 'corrected', game: { version: 2 } } });
    expect((await current()).game).toEqual(corrected(2));
    expect(reply.body.control).toBeUndefined();
  });

  it('keeps both when two arrive at the same time', async () => {
    const replies = await Promise.all([correct(scorer, 1, corrected(2)), correct(other, 1, corrected(3))]);

    expect(replies.map((reply) => reply.status).sort()).toEqual([200, 409]);
    const lost = replies.find((reply) => reply.status === 409)!;
    expect(lost.body).toMatchObject({ error: 'version_conflict', game: { version: 2 } });
    const list = (await versions(scorer)).versions;
    expect(list.map((version: any) => version.game.rounds[0].hearts)).toEqual(
      expect.arrayContaining([corrected(2).rounds[0].hearts, corrected(3).rounds[0].hearts]),
    );
    expect(list.find((version: any) => version.id === lost.body.versionId)).toMatchObject({ side: true });
  });

  it('can be sent again after a lost reply', async () => {
    await correct(scorer, 1, corrected(2));
    const conflict = await correct(other, 1, corrected(3));

    expect(await correct(scorer, 1, corrected(2))).toMatchObject({ status: 200, body: { result: 'unchanged' } });
    expect((await correct(other, 1, corrected(3))).body.versionId).toBe(conflict.body.versionId);
    expect((await versions(scorer)).versions).toHaveLength(3);
  });

  it('is not overwritten by a later upload from the scoring phone', async () => {
    await correct(other, 1, corrected(2));

    const late = await ask('PUT', path, scorer, upload({ editCounter: 2, game: corrected(3) }));

    expect(late.body).toMatchObject({ result: 'sideVersion' });
    expect((await current()).game).toEqual(corrected(2));
  });

  it('that reopens the game gives control to the phone that made it', async () => {
    const reopened: Game = { ...corrected(2), status: 'active', endedAt: undefined };
    expect((await correct(other, 1, reopened)).body).toMatchObject({ error: 'invalid_game', reason: 'device_id' });

    const reply = await correct(other, 1, reopened, { deviceId: PHONE_B });

    expect(reply.body.control).toEqual({ scorerNumber: 1, editCounter: 0 });
    const next = upload({ deviceId: PHONE_B, scorerNumber: 1, game: { ...reopened, rounds: [round(1), round(2)] } });
    expect((await ask('PUT', path, other, next)).body.result).toBe('accepted');
  });

  it('is refused for a game in play, bad data, changed players, or no account', async () => {
    const swapped = { ...finished, players: [...finished.players].reverse() };
    expect((await correct(null, 1, corrected(2))).status).toBe(401);
    expect((await correct(other, 1, swapped)).body.reason).toBe('players_fixed');
    expect((await correct(other, 1, game({ id: '22222222-0000-4000-8000-000000000000' }))).body.reason).toBe('game_id');

    await correct(other, 1, { ...finished, status: 'active' }, { deviceId: PHONE_B });
    expect((await correct(other, 2, corrected(2))).body).toEqual({ error: 'not_finished' });
    expect((await remove(other, 2)).body).toEqual({ error: 'not_finished' });
  });
});

describe('delete and restore', () => {
  it('hides the game from public data, and only the owner restores it', async () => {
    expect((await remove(other, 1)).body).toMatchObject({ result: 'deleted', game: { version: 2 } });
    expect((await remove(other, 1)).body.result).toBe('unchanged');

    const list = (await ask('GET', '/v1/games', null)).body;
    expect(list.games).toEqual([]);
    expect(list.deletedGameIds).toEqual([finished.id]);
    expect((await ask('GET', path, null)).status).toBe(404);
    expect(await restore(other)).toEqual({ status: 403, body: { error: 'not_admin' } });
    expect((await ask('GET', '/v1/deleted-games', other)).status).toBe(403);

    await makeAdmin(scorer);
    expect((await ask('GET', '/v1/deleted-games', scorer)).body.games).toMatchObject([{ id: finished.id }]);
    expect((await versions(scorer)).canRestore).toBe(true);
    expect((await restore(scorer)).body).toMatchObject({ result: 'restored', game: { version: 3 } });
    expect((await current()).game).toEqual(finished);
  });

  it('keeps a late upload or correction as a side version', async () => {
    await remove(other, 1);

    const late = await ask('PUT', path, scorer, upload({ editCounter: 2, game: corrected(3) }));
    const correction = await correct(scorer, 1, corrected(2));

    expect(late.body).toMatchObject({ result: 'sideVersion', deleted: true });
    expect(correction.status).toBe(409);
    expect((await versions(scorer)).versions).toHaveLength(4);
    expect((await ask('GET', path, null)).status).toBe(404);
  });

  it('does not delete a version that the person has not seen', async () => {
    await correct(scorer, 1, corrected(2));

    expect((await remove(other, 1)).body).toMatchObject({ error: 'version_conflict' });
    expect((await current()).version).toBe(2);
  });
});

describe('the version list', () => {
  it('gives every version with its author, without account data', async () => {
    await send('PUT', '/v1/account/player', other, { playerId: playerId(2) });
    await correct(other, 1, corrected(2));

    const list = await versions(scorer);

    expect(list).toMatchObject({
      version: 2,
      deleted: false,
      canRestore: false,
      versions: [
        { number: 2, kind: 'correction', side: false, current: true, author: { playerId: playerId(2), you: false } },
        { number: 1, kind: 'upload', side: false, current: false, author: { playerId: null, you: true } },
      ],
    });
    expect(JSON.stringify(list)).not.toContain(other.account.id);
    expect(JSON.stringify(list)).not.toContain(PHONE_A);
    expect((await ask('GET', `${path}/versions`, null)).status).toBe(401);
  });

  it('lets anyone signed in use a side version', async () => {
    const side = await ask('PUT', path, other, upload({ deviceId: PHONE_B, game: corrected(3) }));

    const reply = await use(other, side.body.versionId, 1);

    expect(reply.body).toMatchObject({ result: 'used', game: { version: 3, game: corrected(3) } });
    expect((await use(other, side.body.versionId, 1)).body.result).toBe('unchanged');
    expect((await versions(scorer)).versions).toHaveLength(3);
    expect((await use(other, '33333333-0000-4000-8000-000000000000', 3)).status).toBe(404);
  });

  it('does not use a version over a change that the person has not seen', async () => {
    const side = await ask('PUT', path, other, upload({ deviceId: PHONE_B, game: corrected(3) }));
    await correct(scorer, 1, corrected(2));

    expect((await use(other, side.body.versionId, 1)).body).toMatchObject({ error: 'version_conflict' });
    expect((await current()).game).toEqual(corrected(2));
  });
});
