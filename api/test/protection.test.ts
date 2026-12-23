import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, upload } from './game-fixtures';
import { call, freshServer, idTokenFor, send, signedIn, type SignedIn } from './support';

// The test configuration allows 10 writes a day for one account and 15 in total.

beforeEach(freshServer);
afterEach(() => vi.restoreAllMocks());

const put = (person: SignedIn, editCounter = 1) =>
  send('PUT', `/v1/games/${game().id}`, person, upload({ editCounter }));

/** The statuses of the uploads, up to and with the first refusal. */
async function uploadUntilRefused(person: SignedIn): Promise<number[]> {
  const statuses: number[] = [];
  for (let edit = 1; edit <= 30 && statuses.at(-1) !== 429; edit++) statuses.push((await put(person, edit)).status);
  return statuses;
}

const succeeded = (statuses: number[]) => statuses.filter((status) => status < 300).length;

const signInAgain = async (claims: Record<string, unknown> = {}) =>
  call('/v1/session', { method: 'POST', body: JSON.stringify({ idToken: await idTokenFor(claims) }) });

describe('daily write limits', () => {
  it('stop one account, and count sign-ins', async () => {
    const person = await signedIn();

    const statuses = await uploadUntilRefused(person);

    expect(succeeded(statuses)).toBe(9);
    const refused = await put(person, 40);
    expect(await refused.json()).toEqual({ error: 'write_limit' });
    expect(Number(refused.headers.get('retry-after'))).toBeGreaterThan(0);
    expect((await signInAgain()).status).toBe(429);
  });

  it('stop all accounts together', async () => {
    await uploadUntilRefused(await signedIn());
    const other = await signedIn({ sub: 'subject-2' });

    expect(succeeded(await uploadUntilRefused(other))).toBe(4);
    expect((await signInAgain({ sub: 'subject-3' })).status).toBe(429);
  });

  it('start again on the next day (UTC)', async () => {
    const person = await signedIn();
    await uploadUntilRefused(person);
    const tomorrow = Date.now() + 24 * 60 * 60 * 1000;
    vi.spyOn(Date, 'now').mockReturnValue(tomorrow);

    expect((await put(person, 40)).status).toBe(200);
  });

  it('leave downloads open', async () => {
    await uploadUntilRefused(await signedIn());

    expect((await call('/v1/games')).status).toBe(200);
  });
});

describe('request limit for each IP address', () => {
  const from = (address: string, path = '/v1/games') => call(path, { headers: { 'cf-connecting-ip': address } });

  it('refuses an address that asks too often, and no other address', async () => {
    let refused: Response | undefined;
    for (let request = 0; request < 1300 && !refused; request++) {
      const response = await from('192.0.2.1');
      if (response.status === 429) refused = response;
    }

    expect(await refused?.json()).toEqual({ error: 'too_many_requests' });
    expect((await from('192.0.2.2')).status).toBe(200);
  });

  it('lets several phones on one network follow a game every 3 seconds', async () => {
    for (let request = 0; request < 6 * 20; request++) {
      expect((await from('192.0.2.3')).status).toBe(200);
    }
  });
});

describe('a blocked account', () => {
  /** The owner blocks with this statement. See api/README.md. */
  const setBlocked = (person: SignedIn, at: number | null) =>
    env.DB.prepare('UPDATE accounts SET blocked_at_ms = ? WHERE id = ?').bind(at, person.account.id).run();

  it('cannot upload, link or sign in, and others can', async () => {
    const person = await signedIn();
    await put(person);
    await setBlocked(person, Date.now());

    const attempts = [
      await put(person, 2),
      await send('PUT', '/v1/account/player', person, { playerId: upload().players[0].id }),
      await send('GET', '/v1/account', person),
      await signInAgain(),
    ];

    for (const response of attempts) {
      expect(response.status).toBe(403);
      expect(await response.json()).toEqual({ error: 'blocked' });
    }
    expect((await put(await signedIn({ sub: 'subject-2' }), 2)).status).toBe(200);
    expect(((await (await call('/v1/games')).json()) as any).games).toHaveLength(1);
  });

  it('works again when the block is removed', async () => {
    const person = await signedIn();
    await setBlocked(person, Date.now());
    await setBlocked(person, null);

    expect((await put(person)).status).toBe(201);
  });
});
