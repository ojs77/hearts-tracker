import { Refusal } from './refusal';

export type WriteLimits = Readonly<{ account: number; total: number }>;

const ALL_ACCOUNTS = '*';
const DAY_MS = 24 * 60 * 60 * 1000;

/** Counts the writes of each UTC day. A refused write adds no row, so abuse costs no database writes. */
export class WriteLimiter {
  constructor(
    private readonly db: D1Database,
    private readonly limits: WriteLimits,
    private readonly now: () => number = Date.now,
  ) {}

  async count(accountId: string): Promise<void> {
    const now = this.now();
    const day = new Date(now).toISOString().slice(0, 10);
    const counted =
      (await this.add(day, accountId, this.limits.account)) && (await this.add(day, ALL_ACCOUNTS, this.limits.total));
    if (!counted) throw new Refusal(429, 'write_limit', Math.ceil((DAY_MS - (now % DAY_MS)) / 1000));
  }

  /** False when the count is at its limit. */
  private async add(day: string, scope: string, limit: number): Promise<boolean> {
    const row = await this.db
      .prepare(`INSERT INTO write_counts (day, scope, count) VALUES (?, ?, 1)
        ON CONFLICT (day, scope) DO UPDATE SET count = count + 1 WHERE count < ?
        RETURNING count`)
      .bind(day, scope, limit)
      .first();
    return row !== null;
  }
}
