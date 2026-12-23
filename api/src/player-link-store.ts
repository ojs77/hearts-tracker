import { Refusal } from './refusal';

/** The link between an account and its player. Every change is recorded. */
export class PlayerLinkStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  async link(accountId: string, playerId: string): Promise<void> {
    try {
      await this.db.batch([
        this.event(accountId, playerId),
        this.db
          .prepare(`INSERT INTO account_players (account_id, player_id) VALUES (?, ?)
            ON CONFLICT (account_id) DO UPDATE SET player_id = excluded.player_id`)
          .bind(accountId, playerId),
      ]);
    } catch (error) {
      if (String(error).includes('UNIQUE constraint failed')) throw new Refusal(409, 'player_taken');
      throw error;
    }
  }

  async unlink(accountId: string): Promise<void> {
    await this.db.batch([
      this.event(accountId, null),
      this.db.prepare('DELETE FROM account_players WHERE account_id = ?').bind(accountId),
    ]);
  }

  /** Records the change from the present link, only when it is a change. Run it before the change. */
  private event(accountId: string, playerId: string | null): D1PreparedStatement {
    return this.db
      .prepare(`INSERT INTO player_link_events (account_id, previous_player_id, player_id, created_at_ms)
        SELECT ?1, previous, ?2, ?3
        FROM (SELECT (SELECT player_id FROM account_players WHERE account_id = ?1) AS previous)
        WHERE previous IS NOT ?2`)
      .bind(accountId, playerId, this.now());
  }
}
