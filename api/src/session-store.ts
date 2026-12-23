import { createSessionToken, hashSessionToken } from './session-token';

const SESSION_IDLE_MS = 30 * 24 * 60 * 60 * 1000;
const SESSION_ABSOLUTE_MS = 365 * 24 * 60 * 60 * 1000;
/** The idle time is written again only after this long, so reading costs no write. */
const REFRESH_MS = 24 * 60 * 60 * 1000;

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

  /**
   * Returns the account ID of a live session, and extends its idle time, at most once a day and
   * never for a blocked account.
   */
  async resolve(token: string): Promise<string | null> {
    const now = this.now();
    const hash = await hashSessionToken(token);
    const row = await this.db
      .prepare(`SELECT s.account_id, s.idle_expires_ms, a.blocked_at_ms FROM sessions s
        JOIN accounts a ON a.id = s.account_id
        WHERE s.token_hash = ? AND s.idle_expires_ms > ? AND s.absolute_expires_ms > ?`)
      .bind(hash, now, now)
      .first<{ account_id: string; idle_expires_ms: number; blocked_at_ms: number | null }>();
    if (!row) return null;
    if (row.blocked_at_ms === null && row.idle_expires_ms < now + SESSION_IDLE_MS - REFRESH_MS) {
      await this.db
        .prepare('UPDATE sessions SET idle_expires_ms = MIN(?, absolute_expires_ms) WHERE token_hash = ?')
        .bind(now + SESSION_IDLE_MS, hash)
        .run();
    }
    return row.account_id;
  }
}
