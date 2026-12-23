/** Reads the versions of a game, and writes the changes that the server makes itself. */
import type { GameDocument } from './game';

export type VersionKind = 'upload' | 'correction' | 'delete' | 'restore' | 'use';

export type Version = Readonly<{
  id: string;
  number: number;
  kind: VersionKind;
  side: boolean;
  schemaVersion: number;
  game: GameDocument;
  createdAtMs: number;
  accountId: string;
  authorPlayerId: string | null;
}>;

export type NewVersion = Readonly<{
  number: number;
  kind: VersionKind;
  accountId: string;
  schemaVersion: number;
  game: GameDocument;
  baseVersion?: number;
}>;

export type Change = NewVersion & Readonly<{ deleted: boolean; deviceId: string }>;

type VersionRow = {
  id: string; number: number; kind: VersionKind; side: number; schema_version: number; document: string;
  created_at_ms: number; account_id: string; player_id: string | null;
};

const SELECT = `SELECT v.id, v.number, v.kind, v.side, v.schema_version, v.document, v.created_at_ms,
  v.account_id, p.player_id
  FROM game_versions v LEFT JOIN account_players p ON p.account_id = v.account_id`;

const toVersion = (row: VersionRow): Version => ({
  id: row.id,
  number: row.number,
  kind: row.kind,
  side: row.side === 1,
  schemaVersion: row.schema_version,
  game: JSON.parse(row.document) as GameDocument,
  createdAtMs: row.created_at_ms,
  accountId: row.account_id,
  authorPlayerId: row.player_id,
});

export class HistoryStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  /** Newest first. */
  async list(gameId: string): Promise<Version[]> {
    const { results } = await this.db
      .prepare(`${SELECT} WHERE v.game_id = ? ORDER BY v.number DESC`)
      .bind(gameId.toLowerCase())
      .all<VersionRow>();
    return results.map(toVersion);
  }

  async find(gameId: string, versionId: string): Promise<Version | null> {
    const row = await this.db
      .prepare(`${SELECT} WHERE v.game_id = ? AND v.id = ?`)
      .bind(gameId.toLowerCase(), versionId.toLowerCase())
      .first<VersionRow>();
    return row && toVersion(row);
  }

  /** The version that an earlier send of this same correction made. */
  async findCorrection(accountId: string, baseVersion: number, game: GameDocument): Promise<Version | null> {
    const row = await this.db
      .prepare(`${SELECT} WHERE v.game_id = ? AND v.kind = 'correction' AND v.account_id = ?
        AND v.base_version = ? AND v.document = ?`)
      .bind(game.id.toLowerCase(), accountId, baseVersion, JSON.stringify(game))
      .first<VersionRow>();
    return row && toVersion(row);
  }

  /** Keeps a version that the game does not show. Returns its ID. */
  async keepAside(version: NewVersion): Promise<string> {
    const id = crypto.randomUUID();
    await this.insertion(id, version, true).run();
    return id;
  }

  /**
   * Makes a new current version. It takes control from every phone: the scorer number goes up,
   * so a later upload from the old scorer becomes a side version.
   */
  async apply(change: Change): Promise<void> {
    await this.db.batch([
      this.insertion(crypto.randomUUID(), change, false),
      this.db
        .prepare(`UPDATE games SET version = ?, deleted = ?, device_id = ?, scorer_number = scorer_number + 1,
          edit_counter = 0 WHERE id = ?`)
        .bind(change.number, change.deleted ? 1 : 0, change.deviceId, change.game.id.toLowerCase()),
    ]);
  }

  /** The empty device ID never matches an upload. */
  private insertion(id: string, version: NewVersion, side: boolean): D1PreparedStatement {
    return this.db
      .prepare(`INSERT INTO game_versions (id, game_id, number, side, account_id, device_id, scorer_number,
          edit_counter, schema_version, document, created_at_ms, kind, base_version)
        VALUES (?, ?, ?, ?, ?, '', 0, 0, ?, ?, ?, ?, ?)`)
      .bind(id, version.game.id.toLowerCase(), version.number, side ? 1 : 0, version.accountId, version.schemaVersion,
        JSON.stringify(version.game), this.now(), version.kind, version.baseVersion ?? null);
  }
}
