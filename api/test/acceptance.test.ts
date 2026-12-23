/** Faults that the acceptance review found. */
import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, PHONE_A, PHONE_B, playerId, players, round, upload, type Game, type Upload } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

let scorer: SignedIn;
let other: SignedIn;

const DAY = 24 * 60 * 60 * 1000;
const started = game({ rounds: [round(1)] });
const further: Game = { ...started, rounds: [round(1), round(2)] };
const path = `/v1/games/${started.id}`;

beforeEach(async () => {
  await freshServer();
  scorer = await signedIn();
  other = await signedIn({ sub: 'subject-2' });
  await send('PUT', path, scorer, upload({ game: started }));
});

afterEach(() => vi.restoreAllMocks());

async function ask(method: string, to: string, person: SignedIn | null, body?: unknown) {
  const response = await send(method, to, person, body);
  return { status: response.status, body: (await response.json()) as any };
}

const claim = () => ask('POST', `${path}/claim`, other, { deviceId: PHONE_B });
const handOver = (claimId: string, changes: Partial<Upload>) =>
  ask('POST', `${path}/handover`, scorer, { ...upload(changes), claimId });
const current = async () => (await ask('GET', path, null)).body.game;
const versions = async () => (await ask('GET', `${path}/versions`, scorer)).body;

describe('a handover that is sent again', () => {
  it('keeps what the first send did not hold, and says so', async () => {
    const asked = await claim();
    await handOver(asked.body.claim.id, { editCounter: 1, game: started });

    const again = await handOver(asked.body.claim.id, { editCounter: 2, game: further });

    expect(again.body).toMatchObject({ result: 'handedOver', keptAside: true });
    expect((await current()).game).toEqual(started);
    const list = (await versions()).versions;
    expect(list.find((version: any) => version.side)?.game).toEqual(further);
  });

  it('says nothing about a side version when it holds nothing new', async () => {
    const asked = await claim();
    await handOver(asked.body.claim.id, { editCounter: 2, game: further });

    const again = await handOver(asked.body.claim.id, { editCounter: 2, game: further });

    expect(again.body.result).toBe('handedOver');
    expect(again.body.keptAside).toBeUndefined();
  });
});

describe('an upload with an old scorer number', () => {
  it('from the phone that has control says that it has control', async () => {
    await send('PUT', path, scorer, upload({ editCounter: 2, game: { ...started, status: 'paused' } }));
    await claim();

    const mine = await ask('PUT', path, other, upload({ deviceId: PHONE_B, editCounter: 3, game: further }));
    const theirs = await ask('PUT', path, scorer, upload({ editCounter: 4, game: further }));

    expect(mine.body).toMatchObject({ result: 'sideVersion', controls: true, game: { scorerNumber: 1 } });
    expect(theirs.body.result).toBe('sideVersion');
    expect(theirs.body.controls).toBeUndefined();
  });
});

describe('"Use this version"', () => {
  const firstVersion = async () => (await versions()).versions.at(-1).id;
  const use = async (person: SignedIn, versionId: string, deviceId: string) =>
    ask('POST', `${path}/versions/${versionId}/use`, person, { version: (await current()).version, deviceId });

  beforeEach(async () => {
    await send('PUT', path, scorer, upload({ editCounter: 2, game: further }));
  });

  it('for a game in play is only for the phone that controls it', async () => {
    const refused = await use(other, await firstVersion(), PHONE_B);

    expect(refused).toMatchObject({ status: 409, body: { error: 'not_controller' } });
    expect((await current()).game).toEqual(further);
    expect((await use(scorer, await firstVersion(), PHONE_A)).body.result).toBe('used');
  });

  it('cannot change the players after the first round', async () => {
    const others = game({ players: [0, 1, 2, 4].map(playerId), rounds: [] });
    await send('PUT', path, other, upload({ deviceId: PHONE_B, game: others, players: players(5) }));
    const side = (await versions()).versions.find((version: any) => version.side).id;

    const refused = await use(scorer, side, PHONE_A);

    expect(refused).toMatchObject({ status: 422, body: { reason: 'players_fixed' } });
    expect((await current()).game).toEqual(further);
  });
});

describe('the session of a signed-in request', () => {
  const expiry = async () =>
    (await env.DB.prepare('SELECT idle_expires_ms AS at FROM sessions WHERE account_id = ?')
      .bind(scorer.account.id)
      .first<{ at: number }>())!.at;
  const later = (ms: number) => {
    const then = Date.now() + ms;
    vi.spyOn(Date, 'now').mockReturnValue(then);
  };
  const account = () => send('GET', '/v1/account', scorer);

  it('is written at most once a day', async () => {
    const first = await expiry();
    later(DAY / 2);
    expect((await account()).status).toBe(200);
    expect(await expiry()).toBe(first);

    later(DAY);
    await account();
    expect(await expiry()).toBeGreaterThan(first);
  });

  it('is not written for a blocked account', async () => {
    const first = await expiry();
    await env.DB.prepare('UPDATE accounts SET blocked_at_ms = 1 WHERE id = ?').bind(scorer.account.id).run();
    later(2 * DAY);

    expect((await account()).status).toBe(403);
    expect(await expiry()).toBe(first);
  });
});
