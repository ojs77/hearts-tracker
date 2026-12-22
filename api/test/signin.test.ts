import { applyD1Migrations } from 'cloudflare:test';
import { env, exports } from 'cloudflare:workers';
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { FakeGoogle } from './fake-google';

type SignIn = { sessionToken: string; account: { id: string; provider: string; displayName: string | null } };

let google: FakeGoogle;

beforeAll(async () => {
  google = await FakeGoogle.create();
});

beforeEach(async () => {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  await env.DB.batch([env.DB.prepare('DELETE FROM sessions'), env.DB.prepare('DELETE FROM accounts')]);
  vi.spyOn(globalThis, 'fetch').mockImplementation(async () => google.certificates());
});

afterEach(() => vi.restoreAllMocks());

function call(path: string, init?: RequestInit): Promise<Response> {
  return exports.default.fetch(new Request(`https://api.example${path}`, init));
}

function signIn(idToken: string): Promise<Response> {
  return call('/v1/session', { method: 'POST', body: JSON.stringify({ idToken }) });
}

async function signedIn(claims: Record<string, unknown> = {}): Promise<SignIn> {
  const response = await signIn(await google.idToken(claims));
  expect(response.status).toBe(201);
  return response.json();
}

function getAccount(sessionToken?: string): Promise<Response> {
  return call('/v1/account', sessionToken ? { headers: { authorization: `Bearer ${sessionToken}` } } : undefined);
}

async function storedRows(): Promise<string> {
  const accounts = await env.DB.prepare('SELECT * FROM accounts').all();
  const sessions = await env.DB.prepare('SELECT * FROM sessions').all();
  return JSON.stringify([accounts.results, sessions.results]);
}

describe('sign in with Google', () => {
  it('returns a session token that confirms the account', async () => {
    const { sessionToken, account } = await signedIn();

    const response = await getAccount(sessionToken);

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ account });
    expect(account).toMatchObject({ provider: 'google', displayName: 'Test Player' });
  });

  it('keeps one account for each subject, with a new session for each sign-in', async () => {
    const first = await signedIn();
    const again = await signedIn();
    const other = await signedIn({ sub: 'subject-2' });

    expect(again.account.id).toBe(first.account.id);
    expect(again.sessionToken).not.toBe(first.sessionToken);
    expect(other.account.id).not.toBe(first.account.id);
  });

  it('stores only a hash of the session token', async () => {
    const { sessionToken } = await signedIn();

    const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(sessionToken));
    const hash = [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, '0')).join('');
    const rows = await storedRows();
    expect(rows).toContain(hash);
    expect(rows).not.toContain(sessionToken);
  });

  it.each([
    ['no name', { name: undefined }],
    ['an email address as the name', { name: 'person@example.com' }],
  ])('never stores or returns the email address when Google gives %s', async (_case, claims) => {
    const signInResult = await signedIn(claims);
    const account = await (await getAccount(signInResult.sessionToken)).text();

    expect(signInResult.account.displayName).toBeNull();
    for (const text of [JSON.stringify(signInResult), account, await storedRows()]) {
      expect(text).not.toContain('person');
    }
  });

  it.each([
    ['a forged signature', () => google.forgedIdToken()],
    ['another issuer', () => google.idToken({ iss: 'https://issuer.invalid' })],
    ['another audience', () => google.idToken({ aud: 'other-client.invalid' })],
    ['an expired token', () => google.idToken({ exp: Math.floor(Date.now() / 1000) - 1 })],
    ['text that is not a token', async () => 'not-a-token'],
  ])('rejects %s and creates nothing', async (_case, makeToken) => {
    const response = await signIn(await makeToken());

    expect(response.status).toBe(401);
    expect(await storedRows()).toBe('[[],[]]');
  });
});

describe('account check', () => {
  it.each([
    ['no session token', undefined],
    ['an unknown session token', 'A'.repeat(43)],
  ])('refuses %s', async (_case, token) => {
    expect((await getAccount(token)).status).toBe(401);
  });

  it('refuses an expired session', async () => {
    const { sessionToken } = await signedIn();
    await env.DB.prepare('UPDATE sessions SET idle_expires_ms = 0').run();

    expect((await getAccount(sessionToken)).status).toBe(401);
  });
});
