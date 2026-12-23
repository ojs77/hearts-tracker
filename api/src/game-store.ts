import type { GameDocument, Upload } from './game';
import type { Control } from './upload-rules';

/** A version of a game, as anyone may see it. */
export type PublicGame = Readonly<{ id: string; version: number; schemaVersion: number; game: GameDocument }>;

export type StoredGame = Readonly<{ current: PublicGame; control: Control; latestNumber: number; deleted: boolean }>;

export type StoredVersion = Readonly<{ id: string; side: boolean }>;

type GameRow = { version: number; schema_version: number; document: string };
type StoredRow = GameRow & {
  device_id: string; scorer_number: number; edit_counter: number; deleted: number; latest: number;
};

const CURRENT = `FROM games g JOIN game_versions v ON v.game_id = g.id AND v.number = g.version`;

function toPublic(row: GameRow): PublicGame {
  const game = JSON.parse(row.document) as GameDocument;
  return { id: game.id, version: row.version, schemaVersion: row.schema_version, game };
}

/** Games and their versions. Game IDs are keys in lower case. */
export class GameStore {
  constructor(private readonly db: D1Database, private readonly now: () => number = Date.now) {}

  list(): Promise<PublicGame[]> {
    return this.listWhere(false);
  }

  listDeleted(): Promise<PublicGame[]> {
    return this.listWhere(true);
  }

  private async listWhere(deleted: boolean): Promise<PublicGame[]> {
    const { results } = await this.db
      .prepare(`SELECT g.version, v.schema_version, v.document ${CURRENT}
        WHERE g.deleted = ? ORDER BY json_extract(v.document, '$.startedAt') DESC, g.id`)
      .bind(deleted ? 1 : 0)
      .all<GameRow>();
    return results.map(toPublic);
  }

  async find(id: string): Promise<StoredGame | null> {
    const row = await this.db
      .prepare(`SELECT g.version, g.device_id, g.scorer_number, g.edit_counter, g.deleted, v.schema_version, v.document,
          (SELECT MAX(number) FROM game_versions WHERE game_id = g.id) AS latest
        ${CURRENT} WHERE g.id = ?`)
      .bind(id.toLowerCase())
      .first<StoredRow>();
    return row && {
      current: toPublic(row),
      control: { deviceId: row.device_id, scorerNumber: row.scorer_number, editCounter: row.edit_counter },
      latestNumber: row.latest,
      deleted: row.deleted === 1,
    };
  }

  /** The version that an earlier send of this same upload made. */
  async findSent(upload: Upload): Promise<StoredVersion | null> {
    const row = await this.db
      .prepare(`SELECT id, side FROM game_versions
        WHERE game_id = ? AND device_id = ? AND scorer_number = ? AND edit_counter = ? AND document = ?`)
      .bind(upload.game.id.toLowerCase(), upload.deviceId, upload.scorerNumber, upload.editCounter,
        JSON.stringify(upload.game))
      .first<{ id: string; side: number }>();
    return row && { id: row.id, side: row.side === 1 };
  }

  /** The first version of a new game. The batch fails if the game exists by then. */
  creation(upload: Upload, accountId: string): D1PreparedStatement[] {
    const id = upload.game.id.toLowerCase();
    return [
      this.db
        .prepare('INSERT INTO games (id, version, device_id, scorer_number, edit_counter) VALUES (?, 1, ?, ?, ?)')
        .bind(id, upload.deviceId, upload.scorerNumber, upload.editCounter),
      this.version(crypto.randomUUID(), upload, accountId, 1, false),
    ];
  }

  /** A new current version. The batch fails if another version has taken the number. */
  acceptance(upload: Upload, accountId: string, number: number): D1PreparedStatement[] {
    return [
      this.version(crypto.randomUUID(), upload, accountId, number, false),
      this.db
        .prepare('UPDATE games SET version = ?, edit_counter = ? WHERE id = ?')
        .bind(number, upload.editCounter, upload.game.id.toLowerCase()),
    ];
  }

  /** The version of an upload, without a change of the game row. */
  upload(upload: Upload, accountId: string, number: number): D1PreparedStatement[] {
    return [this.version(crypto.randomUUID(), upload, accountId, number, false)];
  }

  /** A version that is kept but not shown. */
  sideVersion(id: string, upload: Upload, accountId: string, number: number): D1PreparedStatement[] {
    return [this.version(id, upload, accountId, number, true)];
  }

  /** The present game again, under a new number. */
  copy(stored: StoredGame, accountId: string, number: number): D1PreparedStatement[] {
    const { game, schemaVersion } = stored.current;
    return [
      this.db
        .prepare(`INSERT INTO game_versions (id, game_id, number, side, account_id, device_id, scorer_number,
            edit_counter, schema_version, document, created_at_ms)
          VALUES (?, ?, ?, 0, ?, '', 0, 0, ?, ?, ?)`)
        .bind(crypto.randomUUID(), game.id.toLowerCase(), number, accountId, schemaVersion, JSON.stringify(game),
          this.now()),
    ];
  }

  /** Gives the game to another phone. An upload from the old scorer is a side version from then on. */
  passControl(gameId: string, number: number, deviceId: string): D1PreparedStatement {
    return this.db
      .prepare(`UPDATE games SET version = ?, device_id = ?, scorer_number = scorer_number + 1, edit_counter = 0
        WHERE id = ?`)
      .bind(number, deviceId, gameId.toLowerCase());
  }

  private version(id: string, upload: Upload, accountId: string, number: number, side: boolean): D1PreparedStatement {
    return this.db
      .prepare(`INSERT INTO game_versions (id, game_id, number, side, account_id, device_id, scorer_number,
          edit_counter, schema_version, document, created_at_ms)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
      .bind(id, upload.game.id.toLowerCase(), number, side ? 1 : 0, accountId, upload.deviceId, upload.scorerNumber,
        upload.editCounter, upload.schemaVersion, JSON.stringify(upload.game), this.now());
  }
}
