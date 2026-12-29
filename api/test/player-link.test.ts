import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, PHONE_A, playerId, round, upload } from './game-fixtures';
import { call, freshServer, send, signedIn, type SignedIn } from './support';

let person: SignedIn;

beforeEach(async () => {
  await freshServer();
  person = await signedIn();
  await send('PUT', `/v1/games/${game().id}`, person, upload());
});

afterEach(() => vi.restoreAllMocks());

const link = (who: SignedIn | null, player: unknown) => send('PUT', '/v1/account/player', who, { playerId: player });
const unlink = (who: SignedIn) => send('DELETE', '/v1/account/player', who);
const linkedPlayer = async (who: SignedIn) =>
  ((await (await send('GET', '/v1/account', who)).json()) as any).account.playerId;

async function audit() {
  const { results } = await env.DB
    .prepare('SELECT account_id, previous_player_id, player_id FROM player_link_events ORDER BY rowid')
    .all();
  return results;
}

describe('"This is me"', () => {
  it('links the account to a player, and can be undone', async () => {
    expect(await linkedPlayer(person)).toBeNull();

    const linked = await link(person, playerId(0));

    expect(linked.status).toBe(200);
    expect(await linked.json()).toMatchObject({ account: { id: person.account.id, playerId: playerId(0) } });
    expect(await linkedPlayer(person)).toBe(playerId(0));
    expect((await unlink(person)).status).toBe(200);
    expect(await linkedPlayer(person)).toBeNull();
  });

  it('gives one player to one account only', async () => {
    const other = await signedIn({ sub: 'subject-2' });
    await link(person, playerId(0));

    const taken = await link(other, playerId(0));

    expect(taken.status).toBe(409);
    expect(await taken.json()).toEqual({ error: 'player_taken' });
    expect(await linkedPlayer(other)).toBeNull();
  });

  it('frees the earlier player when the account takes another, and records each change', async () => {
    const other = await signedIn({ sub: 'subject-2' });
    await link(person, playerId(0));
    await link(person, playerId(0));
    await link(person, playerId(1));

    expect((await link(other, playerId(0))).status).toBe(200);
    await unlink(person);
    await unlink(person);

    const [me, them] = [person.account.id, other.account.id];
    expect(await audit()).toEqual([
      { account_id: me, previous_player_id: null, player_id: playerId(0) },
      { account_id: me, previous_player_id: playerId(0), player_id: playerId(1) },
      { account_id: them, previous_player_id: null, player_id: playerId(0) },
      { account_id: me, previous_player_id: playerId(1), player_id: null },
    ]);
  });

  it.each([
    ['an unknown player', '99999999-0000-4000-8000-000000000000', 404],
    ['no player ID', undefined, 422],
  ])('refuses %s', async (_case, player, status) => {
    expect((await link(person, player)).status).toBe(status);
    expect(await audit()).toEqual([]);
  });

  it('needs a signed-in person', async () => {
    expect((await link(null, playerId(0))).status).toBe(401);
  });
});

describe('public data', () => {
  it('has no account name, email address or ID, and no link to a player', async () => {
    const who = await signedIn({ sub: 'private-subject', name: 'Private Person', email: 'private@example.com' });
    const second = upload({ editCounter: 2, game: game({ rounds: [round(1)] }) });
    await send('PUT', `/v1/games/${game().id}`, person, second);
    await send('PUT', `/v1/games/${game().id}`, who, upload({ deviceId: 'DEVICE-PRIVATE-01', editCounter: 3 }));
    expect((await link(who, playerId(2))).status).toBe(200);

    const replies = [
      await call('/v1/games'),
      await call(`/v1/games/${game().id}`),
      await call('/v1/account'),
      await call('/v1/account/player'),
    ];
    const text = (await Promise.all(replies.map(async (reply) => `${await reply.text()}${[...reply.headers]}`))).join();

    const secrets = [
      'Private Person', 'private@', 'private-subject', who.account.id, who.sessionToken, 'DEVICE-PRIVATE-01',
      'Test Player', 'person@', 'subject-1', person.account.id, person.sessionToken, PHONE_A,
      'account', 'email', 'displayName', 'deviceId', 'linked',
    ];
    for (const secret of secrets) expect(text).not.toContain(secret);
    expect(text).toContain('North');
  });
});
