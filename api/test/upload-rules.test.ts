import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, PHONE_B, round, upload, type Upload } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

let scorer: SignedIn;

beforeEach(async () => {
  await freshServer();
  scorer = await signedIn();
});

afterEach(() => vi.restoreAllMocks());

async function put(body: Upload, person: SignedIn | null = scorer) {
  const response = await send('PUT', `/v1/games/${body.game.id}`, person, body);
  return { status: response.status, body: (await response.json()) as any };
}

async function versions() {
  const { results } = await env.DB
    .prepare('SELECT number, side, account_id, device_id, edit_counter, document FROM game_versions ORDER BY number')
    .all<{ number: number; side: number; account_id: string; device_id: string; edit_counter: number; document: string }>();
  return results;
}

async function currentGame() {
  const response = await send('GET', `/v1/games/${game().id}`, null);
  return ((await response.json()) as any).game;
}

const oneRound = game({ rounds: [round(1)] });
const twoRounds = game({ rounds: [round(1), round(2)] });

describe('rule 1: a new game', () => {
  it('is created, and the sending phone controls it', async () => {
    const created = await put(upload());
    const next = await put(upload({ editCounter: 2, game: oneRound }));

    expect(created.status).toBe(201);
    expect(created.body).toEqual({
      result: 'created',
      game: { id: game().id, version: 1, scorerNumber: 0, editCounter: 1, schemaVersion: 1, game: game() },
    });
    expect(next.body.result).toBe('accepted');
  });

  it('needs a signed-in person', async () => {
    expect((await put(upload(), null)).status).toBe(401);
    expect(await versions()).toEqual([]);
  });
});

describe('rule 2: the controlling phone, the current scorer number and a higher edit', () => {
  it('is accepted, and every accepted version is kept with its author', async () => {
    await put(upload());

    const accepted = await put(upload({ editCounter: 5, game: oneRound }));

    expect(accepted.status).toBe(200);
    expect(accepted.body).toMatchObject({ result: 'accepted', game: { version: 2, editCounter: 5, game: oneRound } });
    const rows = await versions();
    expect(rows.map((row) => [row.number, row.side, row.account_id, row.edit_counter])).toEqual([
      [1, 0, scorer.account.id, 1],
      [2, 0, scorer.account.id, 5],
    ]);
    expect(JSON.parse(rows[0].document).rounds).toEqual([]);
  });
});

describe('rule 3: a repeat or a lower edit from the same phone', () => {
  it.each([
    ['a repeat', 3],
    ['a lower edit', 2],
  ])('changes nothing and returns the current state: %s', async (_case, editCounter) => {
    await put(upload());
    await put(upload({ editCounter: 3, game: twoRounds }));

    const again = await put(upload({ editCounter, game: editCounter === 3 ? twoRounds : oneRound }));

    expect(again.status).toBe(200);
    expect(again.body).toMatchObject({ result: 'unchanged', game: { version: 2, editCounter: 3, game: twoRounds } });
    expect(await versions()).toHaveLength(2);
  });

  it('makes a lost reply for a new game harmless', async () => {
    await put(upload());

    const retry = await put(upload());

    expect(retry.body).toMatchObject({ result: 'unchanged', game: { version: 1 } });
    expect(await versions()).toHaveLength(1);
  });
});

describe('rule 4: anything else is a side version', () => {
  it.each([
    ['another phone', { deviceId: PHONE_B, editCounter: 9 }],
    ['another scorer number', { scorerNumber: 1, editCounter: 9 }],
  ])('keeps the upload and leaves the game as it is: %s', async (_case, changes) => {
    await put(upload());
    await put(upload({ editCounter: 2, game: oneRound }));

    const side = await put(upload({ ...changes, game: twoRounds }));

    expect(side.status).toBe(200);
    expect(side.body).toMatchObject({ result: 'sideVersion', game: { version: 2, game: oneRound } });
    expect(side.body.versionId).toEqual(expect.any(String));
    expect(await currentGame()).toMatchObject({ version: 2, game: oneRound });
    const last = (await versions()).at(-1)!;
    expect([last.number, last.side]).toEqual([3, 1]);
    expect(JSON.parse(last.document)).toEqual(twoRounds);
  });

  it('does not take control away from the phone that has it', async () => {
    await put(upload());
    await put(upload({ deviceId: PHONE_B, editCounter: 9, game: oneRound }));

    const next = await put(upload({ editCounter: 2, game: twoRounds }));

    expect(next.body).toMatchObject({ result: 'accepted', game: { version: 3, game: twoRounds } });
  });

  it('keeps one copy when the same side upload is sent again', async () => {
    await put(upload());
    const first = await put(upload({ deviceId: PHONE_B, game: oneRound }));

    const retry = await put(upload({ deviceId: PHONE_B, game: oneRound }));

    expect(retry.body).toMatchObject({ result: 'sideVersion', versionId: first.body.versionId });
    expect(await versions()).toHaveLength(2);
  });
});

describe('uploads at the same time', () => {
  it('lose nothing when two phones create the same game', async () => {
    const replies = await Promise.all([
      put(upload({ game: oneRound })),
      put(upload({ deviceId: PHONE_B, game: twoRounds })),
    ]);

    expect(replies.map((reply) => reply.body.result).sort()).toEqual(['created', 'sideVersion']);
    expect(await versions()).toHaveLength(2);
  });

  it('keep every upload, each with its own version number', async () => {
    await put(upload());

    await Promise.all([
      put(upload({ editCounter: 2, game: oneRound })),
      put(upload({ deviceId: PHONE_B, editCounter: 2, game: twoRounds })),
    ]);

    expect((await versions()).map((row) => row.number)).toEqual([1, 2, 3]);
  });
});
