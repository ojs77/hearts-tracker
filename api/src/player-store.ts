import type { PlayerRecord } from './game';

type PlayerRow = { id: string; name: string; is_regular: number };

const toRecord = (row: PlayerRow): PlayerRecord => ({ id: row.id, name: row.name, isRegular: row.is_regular === 1 });

const marks = (values: readonly unknown[]) => values.map(() => '?').join(', ');

export class PlayerStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  async all(): Promise<PlayerRecord[]> {
    const { results } = await this.db.prepare('SELECT id, name, is_regular FROM players ORDER BY id').all<PlayerRow>();
    return results.map(toRecord);
  }

  async find(ids: readonly string[]): Promise<PlayerRecord[]> {
    const { results } = await this.db
      .prepare(`SELECT id, name, is_regular FROM players WHERE id IN (${marks(ids)}) ORDER BY id`)
      .bind(...ids)
      .all<PlayerRow>();
    return results.map(toRecord);
  }

  /** Statements for the batch of an upload. A player that the server knows is left as it is. */
  insertions(players: readonly PlayerRecord[], accountId: string): D1PreparedStatement[] {
    return players.map((player) =>
      this.db
        .prepare(`INSERT INTO players (id, name, is_regular, created_by, created_at_ms) VALUES (?, ?, ?, ?, ?)
          ON CONFLICT (id) DO NOTHING`)
        .bind(player.id, player.name, player.isRegular ? 1 : 0, accountId, this.now()),
    );
  }
}
