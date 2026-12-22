import type { Account, ProviderIdentity } from './identity';

type AccountRow = { id: string; provider: string; display_name: string | null };

const toAccount = (row: AccountRow): Account => ({
  id: row.id,
  provider: row.provider,
  displayName: row.display_name,
});

export class AccountStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  /** Returns the one account for this provider and subject, creating it on first sign-in. */
  async findOrCreate(identity: ProviderIdentity): Promise<Account> {
    const row = await this.db
      .prepare(`INSERT INTO accounts (id, provider, subject, display_name, created_at_ms)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT (provider, subject) DO UPDATE SET display_name = excluded.display_name
        RETURNING id, provider, display_name`)
      .bind(crypto.randomUUID(), identity.provider, identity.subject, identity.displayName, this.now())
      .first<AccountRow>();
    return toAccount(row!);
  }

  async find(id: string): Promise<Account | null> {
    const row = await this.db
      .prepare('SELECT id, provider, display_name FROM accounts WHERE id = ?')
      .bind(id)
      .first<AccountRow>();
    return row && toAccount(row);
  }
}
