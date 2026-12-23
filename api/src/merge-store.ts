/** Player merges and their undo. Each change is one batch, so two requests cannot make a circle. */
import type { Merge } from './merge-map';
import { Refusal } from './refusal';

type MergeRow = { id: string; from_id: string; into_id: string };

const toMerge = (row: MergeRow): Merge => ({ id: row.id, from: row.from_id, into: row.into_id });

export class MergeStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  /** The merges that are not undone. */
  async active(): Promise<Merge[]> {
    const { results } = await this.db
      .prepare('SELECT id, from_id, into_id FROM player_merges WHERE undone_at_ms IS NULL ORDER BY rowid')
      .all<MergeRow>();
    return results.map(toMerge);
  }

  async isMerged(playerId: string): Promise<boolean> {
    return (await this.mergeOf(playerId)) !== null;
  }

  /** Merges two players that are not merged. The account link moves to the remaining player. */
  async merge(from: string, into: string, accountId: string): Promise<{ merge: Merge; isNew: boolean }> {
    const id = crypto.randomUUID();
    const made = 'EXISTS (SELECT 1 FROM player_merges WHERE id = ?1)';
    const [inserted] = await this.db.batch([
      this.db
        .prepare(`INSERT INTO player_merges (id, from_id, into_id, moved_account_id, created_by, created_at_ms)
          SELECT ?1, ?2, ?3, (SELECT account_id FROM account_players WHERE player_id = ?2), ?4, ?5
          WHERE NOT EXISTS (SELECT 1 FROM player_merges WHERE undone_at_ms IS NULL AND from_id IN (?2, ?3))
            AND (SELECT COUNT(*) FROM account_players WHERE player_id IN (?2, ?3)) < 2`)
        .bind(id, from, into, accountId, this.now()),
      this.linkEvent(made, id),
      this.db
        .prepare(`UPDATE account_players SET player_id = ?2 WHERE player_id = ?3 AND ${made}`)
        .bind(id, into, from),
    ]);
    if (inserted.meta.changes > 0) return { merge: { id, from, into }, isNew: true };
    return { merge: await this.refused(from, into), isNew: false };
  }

  /** Returns false when the merge was undone before. */
  async undo(id: string, accountId: string): Promise<{ merge: Merge; undone: boolean }> {
    const row = await this.db
      .prepare('SELECT id, from_id, into_id FROM player_merges WHERE id = ?')
      .bind(id.toLowerCase())
      .first<MergeRow>();
    if (!row) throw new Refusal(404, 'not_found');
    const now = this.now();
    // The same time and author mark the rows that this batch changed.
    const undoneNow = `EXISTS (SELECT 1 FROM player_merges WHERE id = ?1 AND undone_at_ms = ${now})`;
    // The link moves back only when the account still has the remaining player.
    const stillLinked = `${undoneNow} AND EXISTS (SELECT 1 FROM player_merges m JOIN account_players a
      ON a.account_id = m.moved_account_id AND a.player_id = m.into_id WHERE m.id = ?1)`;
    const [updated] = await this.db.batch([
      this.db
        .prepare(`UPDATE player_merges SET undone_by = ?2, undone_at_ms = ?3
          WHERE id = ?1 AND undone_at_ms IS NULL
            AND NOT EXISTS (SELECT 1 FROM player_merges WHERE undone_at_ms IS NULL AND from_id = ?4)`)
        .bind(row.id, accountId, now, row.into_id),
      this.linkEvent(stillLinked, row.id),
      this.db
        .prepare(`UPDATE account_players SET player_id = ?2 WHERE player_id = ?3 AND ${stillLinked}`)
        .bind(row.id, row.from_id, row.into_id),
    ]);
    const merge = toMerge(row);
    if (updated.meta.changes > 0) return { merge, undone: true };
    if ((await this.mergeOf(row.from_id))?.id === row.id) throw new Refusal(409, 'later_merge');
    return { merge, undone: false };
  }

  /** Records that the link moves between the two players of the merge. Run it before the move. */
  private linkEvent(condition: string, mergeId: string): D1PreparedStatement {
    return this.db
      .prepare(`INSERT INTO player_link_events (account_id, previous_player_id, player_id, created_at_ms)
        SELECT a.account_id, a.player_id, CASE a.player_id WHEN m.from_id THEN m.into_id ELSE m.from_id END, ?2
        FROM player_merges m JOIN account_players a ON a.account_id = m.moved_account_id
          AND a.player_id = CASE WHEN m.undone_at_ms IS NULL THEN m.from_id ELSE m.into_id END
        WHERE m.id = ?1 AND ${condition}`)
      .bind(mergeId, this.now());
  }

  /** Why the merge was not made. A repeat of a merge that exists is not an error. */
  private async refused(from: string, into: string): Promise<Merge> {
    const earlier = await this.mergeOf(from);
    if (earlier?.into === into) return earlier;
    if (earlier || (await this.isMerged(into))) throw new Refusal(409, 'player_merged');
    throw new Refusal(409, 'both_linked');
  }

  private async mergeOf(from: string): Promise<Merge | null> {
    const row = await this.db
      .prepare('SELECT id, from_id, into_id FROM player_merges WHERE undone_at_ms IS NULL AND from_id = ?')
      .bind(from)
      .first<MergeRow>();
    return row && toMerge(row);
  }
}
