/** The one request of each game to take it over, and who was last given it. */

export type Claim = Readonly<{
  id: string;
  deviceId: string;
  accountId: string;
  askedAtMs: number;
  granted: boolean;
  /** The player that the account of this request links to. */
  playerId: string | null;
}>;

type ClaimRow = {
  id: string; device_id: string; account_id: string; asked_at_ms: number; granted_at_ms: number | null;
  player_id: string | null;
};

/** A request that its phone has not repeated for this long counts for nothing. */
const LIFE_MS = 15_000;

export class ClaimStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  async find(gameId: string): Promise<Claim | null> {
    const row = await this.db
      .prepare(`SELECT c.id, c.device_id, c.account_id, c.asked_at_ms, c.granted_at_ms, p.player_id
        FROM game_claims c LEFT JOIN account_players p ON p.account_id = c.account_id WHERE c.game_id = ?`)
      .bind(gameId.toLowerCase())
      .first<ClaimRow>();
    return row && {
      id: row.id,
      deviceId: row.device_id,
      accountId: row.account_id,
      askedAtMs: row.asked_at_ms,
      granted: row.granted_at_ms !== null,
      playerId: row.player_id,
    };
  }

  /** Waiting for the scoring phone to hand over. */
  isPending(claim: Claim | null): claim is Claim {
    return !!claim && !claim.granted && this.now() - claim.askedAtMs <= LIFE_MS;
  }

  async ask(gameId: string, id: string, deviceId: string, accountId: string): Promise<void> {
    await this.save(gameId, id, deviceId, accountId, null).run();
  }

  /** For the batch that gives this phone the game. */
  grant(gameId: string, id: string, deviceId: string, accountId: string): D1PreparedStatement {
    return this.save(gameId, id, deviceId, accountId, this.now());
  }

  async keepAlive(gameId: string): Promise<void> {
    await this.db
      .prepare('UPDATE game_claims SET asked_at_ms = ? WHERE game_id = ?')
      .bind(this.now(), gameId.toLowerCase())
      .run();
  }

  async cancel(gameId: string): Promise<void> {
    await this.db.prepare('DELETE FROM game_claims WHERE game_id = ?').bind(gameId.toLowerCase()).run();
  }

  /** The account of the last upload or grant of the phone that controls the game. */
  async scorerPlayer(gameId: string, deviceId: string): Promise<string | null> {
    const id = gameId.toLowerCase();
    const row = await this.db
      .prepare(`SELECT p.player_id FROM (
          SELECT account_id, granted_at_ms AS at FROM game_claims
            WHERE game_id = ?1 AND device_id = ?2 AND granted_at_ms IS NOT NULL
          UNION ALL
          SELECT account_id, created_at_ms AS at FROM game_versions WHERE game_id = ?1 AND device_id = ?2
          ORDER BY at DESC LIMIT 1
        ) latest LEFT JOIN account_players p ON p.account_id = latest.account_id`)
      .bind(id, deviceId)
      .first<{ player_id: string | null }>();
    return row?.player_id ?? null;
  }

  private save(
    gameId: string, id: string, deviceId: string, accountId: string, grantedAtMs: number | null,
  ): D1PreparedStatement {
    return this.db
      .prepare(`INSERT OR REPLACE INTO game_claims (game_id, id, device_id, account_id, asked_at_ms, granted_at_ms)
        VALUES (?, ?, ?, ?, ?, ?)`)
      .bind(gameId.toLowerCase(), id, deviceId, accountId, this.now(), grantedAtMs);
  }
}
