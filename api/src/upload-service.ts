/** Saves one upload: applies the rules to the stored game and writes the result in one batch. */
import { InvalidUpload, type Upload } from './game';
import type { GameStore, PublicGame, StoredGame } from './game-store';
import type { PlayerStore } from './player-store';
import { decide } from './upload-rules';
import { retryOnTakenNumber } from './version-numbers';

/** The current game, with what only the uploading phone needs. */
export type GameState = PublicGame & Readonly<{ scorerNumber: number; editCounter: number }>;

export type UploadResult = (
  | Readonly<{ result: 'created' | 'accepted' | 'unchanged'; game: GameState }>
  /** `controls`: this phone has control, so only its scorer number is old. */
  | Readonly<{ result: 'sideVersion'; versionId: string; game: GameState; controls?: true }>
) &
  /** Present when the game is deleted. */
  Readonly<{ deleted?: true }>;

function checkPlayersAreFixed(stored: StoredGame, upload: Upload): void {
  const { rounds, players } = stored.current.game;
  if (rounds.length > 0 && players.join() !== upload.game.players.join()) throw new InvalidUpload('players_fixed');
}

export class UploadService {
  constructor(
    private readonly db: D1Database,
    private readonly games: GameStore,
    private readonly players: PlayerStore,
  ) {}

  async save(upload: Upload, accountId: string): Promise<UploadResult> {
    await this.checkPlayersAreKnown(upload);
    const saved = await retryOnTakenNumber(() => this.trySave(upload, accountId));
    const { deleted, control } = (await this.games.find(upload.game.id))!;
    const controls = saved.result === 'sideVersion' && control.deviceId === upload.deviceId;
    return { ...saved, ...(controls && { controls }), ...(deleted && { deleted }) };
  }

  /** The limits of an accepted upload, for a handover. */
  async check(upload: Upload, stored: StoredGame): Promise<void> {
    await this.checkPlayersAreKnown(upload);
    checkPlayersAreFixed(stored, upload);
  }

  /** The last version of the scoring phone, with its new players. */
  handoverVersion(upload: Upload, accountId: string, number: number): D1PreparedStatement[] {
    return [...this.players.insertions(upload.players, accountId), ...this.games.upload(upload, accountId, number)];
  }

  private async checkPlayersAreKnown(upload: Upload): Promise<void> {
    const sent = new Set(upload.players.map((player) => player.id));
    const unsent = upload.game.players.filter((id) => !sent.has(id));
    if (unsent.length === 0) return;
    const known = await this.players.find(unsent);
    if (known.length !== unsent.length) throw new InvalidUpload('unknown_player');
  }

  private async trySave(upload: Upload, accountId: string): Promise<UploadResult> {
    const stored = await this.games.find(upload.game.id);
    const sent = stored && (await this.games.findSent(upload));
    if (sent) {
      return sent.side
        ? { result: 'sideVersion', versionId: sent.id, game: await this.state(upload) }
        : { result: 'unchanged', game: await this.state(upload) };
    }
    const decision = decide(stored?.control ?? null, upload);
    if (decision === 'unchanged') return { result: 'unchanged', game: await this.state(upload) };
    if (decision === 'create') {
      await this.write(upload, accountId, this.games.creation(upload, accountId));
      return { result: 'created', game: await this.state(upload) };
    }
    const number = stored!.latestNumber + 1;
    if (decision === 'accept') {
      checkPlayersAreFixed(stored!, upload);
      await this.write(upload, accountId, this.games.acceptance(upload, accountId, number));
      return { result: 'accepted', game: await this.state(upload) };
    }
    const versionId = crypto.randomUUID();
    await this.write(upload, accountId, this.games.sideVersion(versionId, upload, accountId, number));
    return { result: 'sideVersion', versionId, game: await this.state(upload) };
  }

  /** The players and the version are saved together or not at all. */
  private async write(upload: Upload, accountId: string, statements: D1PreparedStatement[]): Promise<void> {
    await this.db.batch([...this.players.insertions(upload.players, accountId), ...statements]);
  }

  private async state(upload: Upload): Promise<GameState> {
    const { current, control } = (await this.games.find(upload.game.id))!;
    return { ...current, scorerNumber: control.scorerNumber, editCounter: control.editCounter };
  }
}
