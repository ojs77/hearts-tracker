import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, PHONE_A, PHONE_B, playerId, round, upload, type Game, type Upload } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

const PHONE_C = 'DEVICE-C-0000-0003';

let scorer: SignedIn;
let other: SignedIn;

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

const claim = (person: SignedIn | null = other, deviceId = PHONE_B) =>
  ask('POST', `${path}/claim`, person, { deviceId });
const control = (person: SignedIn, deviceId: string) => ask('GET', `${path}/control?deviceId=${deviceId}`, person);
const handOver = (claimId: string, changes: Partial<Upload> = {}) =>
  ask('POST', `${path}/handover`, scorer, { ...upload({ editCounter: 2, game: further, ...changes }), claimId });
const current = async () => (await ask('GET', path, null)).body.game;
const later = (seconds: number) => {
  const then = Date.now() + seconds * 1000;
  vi.spyOn(Date, 'now').mockReturnValue(then);
};

describe('the control of a game', () => {
  it('shows the scoring phone who asks to take over, and who scores', async () => {
    await send('PUT', '/v1/account/player', scorer, { playerId: playerId(0) });
    await send('PUT', '/v1/account/player', other, { playerId: playerId(1) });
    expect((await control(scorer, PHONE_A)).body).toMatchObject({ controls: true, claim: null, status: 'active' });

    const asked = await claim();

    expect(asked).toMatchObject({ status: 200, body: { result: 'waiting' } });
    expect(asked.body.control).toBeUndefined();
    expect((await control(scorer, PHONE_A)).body.claim).toEqual({
      id: asked.body.claim.id,
      playerId: playerId(1),
      yours: false,
    });
    expect((await control(other, PHONE_B)).body).toMatchObject({
      controls: false,
      scorer: { playerId: playerId(0) },
      claim: { yours: true },
    });
  });

  it('needs an account', async () => {
    expect((await claim(null)).status).toBe(401);
    expect((await ask('GET', `${path}/control?deviceId=${PHONE_A}`, null)).status).toBe(401);
  });

  it('keeps the first phone that asks, while it still asks', async () => {
    const first = await claim();
    expect(await claim(other, PHONE_C)).toMatchObject({ status: 409, body: { error: 'claim_pending' } });
    expect((await claim()).body.claim.id).toBe(first.body.claim.id);

    later(16);
    expect((await control(scorer, PHONE_A)).body.claim).toBeNull();
    expect((await claim(other, PHONE_C)).body.result).toBe('waiting');
  });

  it('keeps a request alive while its phone checks, and drops it on cancel', async () => {
    await claim();
    later(10);
    await control(other, PHONE_B);
    later(10);
    expect((await control(scorer, PHONE_A)).body.claim).not.toBeNull();

    expect((await ask('DELETE', `${path}/claim?deviceId=${PHONE_B}`, other)).body.result).toBe('cancelled');
    expect((await control(scorer, PHONE_A)).body.claim).toBeNull();
  });

  it('is not claimed for a game that is over or unknown', async () => {
    await send('PUT', path, scorer, upload({ editCounter: 2, game: { ...started, status: 'endedNoResult' } }));
    expect(await claim()).toMatchObject({ status: 409, body: { error: 'not_in_play' } });

    const unknown = '/v1/games/00000000-0000-4000-8000-000000000999/claim';
    expect((await ask('POST', unknown, other, { deviceId: PHONE_B })).status).toBe(404);
  });
});

describe('a handover', () => {
  it('saves everything and gives control in one step', async () => {
    const asked = await claim();

    const reply = await handOver(asked.body.claim.id);

    expect(reply).toMatchObject({ status: 200, body: { result: 'handedOver' } });
    expect((await current()).game).toEqual(further);
    const granted = await claim();
    expect(granted.body).toMatchObject({ result: 'granted', control: { scorerNumber: 1, editCounter: 0 } });
    expect(granted.body.game.game).toEqual(further);
    const next = upload({ deviceId: PHONE_B, scorerNumber: 1, game: { ...further, status: 'paused' } });
    expect((await ask('PUT', path, other, next)).body.result).toBe('accepted');
    expect((await control(scorer, PHONE_A)).body.controls).toBe(false);
  });

  it('works when the server has every round already', async () => {
    const asked = await claim();

    const reply = await handOver(asked.body.claim.id, { editCounter: 1, game: started });

    expect(reply.body.result).toBe('handedOver');
    expect((await claim()).body.result).toBe('granted');
  });

  it('can be sent again after a lost reply, and later rounds of the old phone are kept aside', async () => {
    const asked = await claim();
    await handOver(asked.body.claim.id);

    expect((await handOver(asked.body.claim.id)).body.result).toBe('handedOver');
    const kept: Game = { ...further, rounds: [round(1), round(2), round(3)] };
    const late = await ask('PUT', path, scorer, upload({ editCounter: 3, game: kept }));

    expect(late.body.result).toBe('sideVersion');
    expect((await current()).game).toEqual(further);
    const list = (await ask('GET', `${path}/versions`, scorer)).body.versions;
    expect(list.map((version: any) => version.game.rounds.length)).toContain(3);
  });

  it('needs a live request, and nothing changes without one', async () => {
    const asked = await claim();
    later(16);

    expect(await handOver(asked.body.claim.id)).toMatchObject({ status: 409, body: { error: 'no_claim' } });
    expect((await current()).game).toEqual(started);
    expect((await control(scorer, PHONE_A)).body.controls).toBe(true);
  });

  it('by a phone that lost control keeps its rounds aside', async () => {
    const asked = await claim();

    const reply = await handOver(asked.body.claim.id, { scorerNumber: 7 });

    expect(reply.body.result).toBe('sideVersion');
    expect((await current()).game).toEqual(started);
  });
});

describe('a paused game', () => {
  const paused: Game = { ...started, status: 'paused' };

  beforeEach(async () => {
    await send('PUT', path, scorer, upload({ editCounter: 2, game: paused }));
  });

  it('is claimed at once by any phone', async () => {
    const reply = await claim();

    expect(reply.body).toMatchObject({ result: 'granted', control: { scorerNumber: 1, editCounter: 0 } });
    expect(reply.body.game.game).toEqual(paused);
    expect((await control(scorer, PHONE_A)).body.controls).toBe(false);
    const late = upload({ editCounter: 3, game: { ...further, status: 'active' } });
    expect((await ask('PUT', path, scorer, late)).body.result).toBe('sideVersion');
  });

  it('can be claimed back', async () => {
    await claim();

    expect((await claim(scorer, PHONE_A)).body).toMatchObject({ result: 'granted', control: { scorerNumber: 2 } });
  });
});
