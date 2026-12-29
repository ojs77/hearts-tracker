import { applyD1Migrations } from 'cloudflare:test';
import { env, exports } from 'cloudflare:workers';
import { expect, vi } from 'vitest';
import { FakeGoogle } from './fake-google';

/** Shared steps for tests that use the API as a phone does. */
export type SignedIn = { sessionToken: string; account: { id: string; displayName: string | null } };

let google: FakeGoogle | undefined;

/** An empty, migrated database, and a Google that signs test tokens. */
export async function freshServer(): Promise<void> {
  await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  const { results } = await env.DB
    .prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE '\\_%' ESCAPE '\\' AND name NOT LIKE 'sqlite%' AND name NOT LIKE 'd1%'")
    .all<{ name: string }>();
  await env.DB.batch([
    env.DB.prepare('PRAGMA defer_foreign_keys = true'),
    ...results.map((table) => env.DB.prepare(`DELETE FROM ${table.name}`)),
  ]);
  const fake = (google ??= await FakeGoogle.create());
  vi.spyOn(globalThis, 'fetch').mockImplementation(async () => fake.certificates());
}

export function call(path: string, init?: RequestInit): Promise<Response> {
  return exports.default.fetch(new Request(`https://api.example${path}`, init));
}

export function idTokenFor(claims: Record<string, unknown> = {}): Promise<string> {
  return google!.idToken(claims);
}

export async function signedIn(claims: Record<string, unknown> = {}): Promise<SignedIn> {
  const body = JSON.stringify({ idToken: await idTokenFor(claims) });
  const response = await call('/v1/session', { method: 'POST', body });
  expect(response.status).toBe(201);
  return response.json();
}

export function send(method: string, path: string, person: SignedIn | null, body?: unknown): Promise<Response> {
  return call(path, {
    method,
    headers: person ? { authorization: `Bearer ${person.sessionToken}` } : {},
    body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
}
