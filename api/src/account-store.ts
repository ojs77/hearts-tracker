import type { Account, ProviderIdentity } from './identity';

type AccountRow = { id: string; provider: string; display_name: string | null; player_id: string | null };

const COLUMNS = `id, provider, display_name,
  (SELECT player_id FROM account_players WHERE account_id = accounts.id) AS player_id`;

const toAccount = (row: AccountRow): Account => ({
  id: row.id,
  provider: row.provider,
  displayName: row.display_name,
  playerId: row.player_id,
});

export class AccountStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  /** Returns the one account for this provider and subject, creating it on first sign-in. */
  async findOrCreate(identity: ProviderIdentity): Promise<Account> {
    const row = await this.db
      .prepare(`INSERT INTO accounts (id, provider, subject, display_name, created_at_ms)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT (provider, subject) DO UPDATE SET display_name = excluded.display_name
        RETURNING ${COLUMNS}`)
      .bind(crypto.randomUUID(), identity.provider, identity.subject, identity.displayName, this.now())
      .first<AccountRow>();
    return toAccount(row!);
  }

  async find(id: string): Promise<Account | null> {
    const row = await this.db
      .prepare(`SELECT ${COLUMNS} FROM accounts WHERE id = ?`)
      .bind(id)
      .first<AccountRow>();
    return row && toAccount(row);
  }

  async isAdministrator(id: string): Promise<boolean> {
    const row = await this.db.prepare('SELECT 1 FROM accounts WHERE id = ? AND is_admin = 1').bind(id).first();
    return row !== null;
  }

  async isBlocked(id: string): Promise<boolean> {
    const row = await this.db.prepare('SELECT 1 FROM accounts WHERE id = ? AND blocked_at_ms IS NOT NULL').bind(id).first();
    return row !== null;
  }
}
