import { createSessionToken, hashSessionToken } from './session-token';

const SESSION_IDLE_MS = 30 * 24 * 60 * 60 * 1000;
const SESSION_ABSOLUTE_MS = 365 * 24 * 60 * 60 * 1000;

export class SessionStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  /** Returns the token. Only its hash is stored. */
  async open(accountId: string): Promise<string> {
    const token = createSessionToken();
    const now = this.now();
    await this.db
      .prepare(`INSERT INTO sessions (token_hash, account_id, created_at_ms, idle_expires_ms, absolute_expires_ms)
        VALUES (?, ?, ?, ?, ?)`)
      .bind(await hashSessionToken(token), accountId, now, now + SESSION_IDLE_MS, now + SESSION_ABSOLUTE_MS)
      .run();
    return token;
  }

  /** Returns the account ID of a live session, and extends its idle time. */
  async resolve(token: string): Promise<string | null> {
    const now = this.now();
    const row = await this.db
      .prepare(`UPDATE sessions SET idle_expires_ms = MIN(?, absolute_expires_ms)
        WHERE token_hash = ? AND idle_expires_ms > ? AND absolute_expires_ms > ?
        RETURNING account_id`)
      .bind(now + SESSION_IDLE_MS, await hashSessionToken(token), now, now)
      .first<{ account_id: string }>();
    return row?.account_id ?? null;
  }
}
