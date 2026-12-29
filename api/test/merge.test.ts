import { env } from 'cloudflare:workers';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { game, playerId, players, round, upload } from './game-fixtures';
import { freshServer, send, signedIn, type SignedIn } from './support';

let person: SignedIn;

beforeEach(async () => {
  await freshServer();
  person = await signedIn();
  await send('PUT', `/v1/games/${game().id}`, person, upload({ players: players(6) }));
});

afterEach(() => vi.restoreAllMocks());

async function ask(method: string, to: string, who: SignedIn | null, body?: unknown) {
  const response = await send(method, to, who, body);
  return { status: response.status, body: (await response.json()) as any };
}

// Players 4 and 5 are on the server, but not in the game.
const [first, second, spare, extra] = [playerId(0), playerId(1), playerId(4), playerId(5)];
const merge = (from: string, into: string, who: SignedIn | null = person) => ask('POST', '/v1/merges', who, { from, into });
const undo = (id: string) => ask('POST', `/v1/merges/${id}/undo`, person, {});
const link = (who: SignedIn, player: string) => ask('PUT', '/v1/account/player', who, { playerId: player });
const linked = async (who: SignedIn) => (await ask('GET', '/v1/account', who)).body.account.playerId;
const publicList = async () => (await ask('GET', '/v1/games', null)).body;

describe('a player merge', () => {
  it('moves the account link, keeps the games, and can be undone', async () => {
    await link(person, spare);
    const before = await publicList();

    const merged = await merge(spare, first);

    expect(merged).toMatchObject({ status: 201, body: { result: 'merged', merge: { from: spare, into: first } } });
    expect(await linked(person)).toBe(first);
    expect(await publicList()).toEqual({ ...before, merges: [merged.body.merge] });

    expect((await undo(merged.body.merge.id)).body.result).toBe('undone');
    expect(await linked(person)).toBe(spare);
    expect(await publicList()).toEqual(before);
    expect((await undo(merged.body.merge.id)).body.result).toBe('unchanged');
  });

  it('is audited', async () => {
    const merged = await merge(spare, first);
    await undo(merged.body.merge.id);

    const row = await env.DB.prepare('SELECT created_by, undone_by, undone_at_ms FROM player_merges').first<any>();

    expect(row).toMatchObject({ created_by: person.account.id, undone_by: person.account.id });
    expect(row.undone_at_ms).toBeGreaterThan(0);
  });

  it('never refuses a game, also one with both players', async () => {
    await merge(second, first);

    const reply = await ask('PUT', `/v1/games/${game().id}`, person, upload({ editCounter: 2, game: game({ rounds: [round(1)] }) }));

    expect(reply.body.result).toBe('accepted');
  });

  it('gives the remaining player with the game of a merged player', async () => {
    await merge(first, spare);

    const one = (await ask('GET', `/v1/games/${game().id}`, null)).body;

    expect(one.merges).toMatchObject([{ from: first, into: spare }]);
    expect(one.players.map((player: any) => player.id)).toContain(spare);
  });

  it('shows the last player of a chain, and is undone from the last step', async () => {
    const one = await merge(extra, spare);
    const two = await merge(spare, first);

    expect((await publicList()).merges).toEqual(
      expect.arrayContaining([{ id: one.body.merge.id, from: extra, into: first }]),
    );
    expect((await undo(one.body.merge.id)).body).toEqual({ error: 'later_merge' });
    await undo(two.body.merge.id);
    expect((await undo(one.body.merge.id)).status).toBe(200);
    expect((await publicList()).merges).toBeUndefined();
  });

  it('accepts only two unmerged players, also when two merges arrive together', async () => {
    const replies = await Promise.all([merge(spare, extra), merge(extra, spare)]);

    expect(replies.map((reply) => reply.status).sort()).toEqual([201, 409]);
    const made = replies.find((reply) => reply.status === 201)!.body.merge;
    expect((await merge(made.from, made.into)).body.result).toBe('unchanged');
    expect((await merge(made.from, first)).body).toEqual({ error: 'player_merged' });
    expect((await link(person, made.from)).body).toEqual({ error: 'player_merged' });
  });

  it('is refused when each player has an account', async () => {
    const other = await signedIn({ sub: 'subject-2' });
    await link(person, spare);
    await link(other, extra);

    expect((await merge(spare, extra)).body).toEqual({ error: 'both_linked' });
    expect(await linked(person)).toBe(spare);
  });

  it.each([
    ['an unknown player', spare, '99999999-0000-4000-8000-000000000000', 404],
    ['one player twice', spare, spare, 422],
  ])('refuses %s', async (_case, from, into, status) => {
    expect((await merge(from, into)).status).toBe(status);
  });

  it('needs a signed-in person', async () => {
    expect((await merge(spare, first, null)).status).toBe(401);
  });
});
