/** Corrections, delete, restore and "Use this version": the changes that any phone can ask for. */
import { InvalidUpload, type GameDocument } from './game';
import type { GameStore, PublicGame, StoredGame } from './game-store';
import type { HistoryStore, VersionKind } from './history-store';
import type { PlayerStore } from './player-store';
import { Refusal } from './refusal';
import { retryOnTakenNumber } from './version-numbers';

export type CorrectionRequest = Readonly<{ version: number; game: GameDocument; deviceId?: string }>;

export type ChangeResult = Readonly<{
  result: 'corrected' | 'deleted' | 'restored' | 'used' | 'unchanged';
  game: PublicGame;
  /** Only for the phone that now controls a game in play. */
  control?: Readonly<{ scorerNumber: number; editCounter: number }>;
}>;

const isInPlay = (game: GameDocument) => game.status === 'active' || game.status === 'paused';
const sameGame = (a: GameDocument, b: GameDocument) => JSON.stringify(a) === JSON.stringify(b);
const conflict = (stored: StoredGame, versionId?: string) =>
  new Refusal(409, 'version_conflict', undefined, { ...(versionId && { versionId }), game: stored.current });

type Draft = Readonly<{
  kind: VersionKind;
  accountId: string;
  game: GameDocument;
  schemaVersion: number;
  deleted?: boolean;
  deviceId?: string;
  baseVersion?: number;
}>;

export class HistoryService {
  constructor(
    private readonly games: GameStore,
    private readonly history: HistoryStore,
    private readonly players: PlayerStore,
  ) {}

  correct(gameId: string, request: CorrectionRequest, accountId: string): Promise<ChangeResult> {
    const { version, game, deviceId } = request;
    const draft = { kind: 'correction', accountId, game, schemaVersion: 1, deviceId, baseVersion: version } as const;
    return this.attempt(gameId, async (stored) => {
      const sent = await this.history.findCorrection(accountId, version, game);
      if (sent) {
        if (sent.side) throw conflict(stored, sent.id);
        return this.unchanged(gameId, deviceId);
      }
      await this.checkPlayers(stored, game);
      // Another change came first. This one is kept, and the person decides again.
      if (stored.current.version !== version) {
        const id = await this.history.keepAside({ ...draft, number: stored.latestNumber + 1 });
        throw conflict(stored, id);
      }
      this.checkFinished(stored);
      return this.change('corrected', stored, draft);
    });
  }

  delete(gameId: string, version: number, accountId: string): Promise<ChangeResult> {
    return this.attempt(gameId, async (stored) => {
      if (stored.deleted) return this.unchanged(gameId);
      if (stored.current.version !== version) throw conflict(stored);
      this.checkFinished(stored);
      return this.change('deleted', stored, { ...this.copyOf(stored), kind: 'delete', accountId, deleted: true });
    });
  }

  restore(gameId: string, accountId: string): Promise<ChangeResult> {
    return this.attempt(gameId, async (stored) => {
      if (!stored.deleted) return this.unchanged(gameId);
      return this.change('restored', stored, { ...this.copyOf(stored), kind: 'restore', accountId });
    });
  }

  use(gameId: string, versionId: string, version: number, accountId: string, deviceId?: string): Promise<ChangeResult> {
    return this.attempt(gameId, async (stored) => {
      const chosen = await this.history.find(gameId, versionId);
      if (!chosen) throw new Refusal(404, 'not_found');
      if (stored.deleted) throw new Refusal(409, 'deleted');
      if (sameGame(chosen.game, stored.current.game)) return this.unchanged(gameId, deviceId);
      if (stored.current.version !== version) throw conflict(stored);
      // Taking over is the one way to get control of a game in play.
      if (stored.current.game.status === 'active' && stored.control.deviceId !== deviceId) {
        throw new Refusal(409, 'not_controller');
      }
      const { game, schemaVersion } = chosen;
      await this.checkPlayers(stored, game);
      return this.change('used', stored, { kind: 'use', accountId, game, schemaVersion, deviceId });
    });
  }

  private attempt(gameId: string, work: (stored: StoredGame) => Promise<ChangeResult>): Promise<ChangeResult> {
    return retryOnTakenNumber(async () => {
      const stored = await this.games.find(gameId);
      if (!stored) throw new Refusal(404, 'not_found');
      return work(stored);
    });
  }

  private copyOf(stored: StoredGame) {
    return { game: stored.current.game, schemaVersion: stored.current.schemaVersion };
  }

  private checkFinished(stored: StoredGame): void {
    if (stored.deleted) throw new Refusal(409, 'deleted');
    if (isInPlay(stored.current.game)) throw new Refusal(409, 'not_finished');
  }

  private async checkPlayers(stored: StoredGame, game: GameDocument): Promise<void> {
    const { rounds, players } = stored.current.game;
    if (players.join() === game.players.join()) return;
    if (rounds.length > 0) throw new InvalidUpload('players_fixed');
    if ((await this.players.find(game.players)).length !== game.players.length) {
      throw new InvalidUpload('unknown_player');
    }
  }

  /** A game in play needs a scoring phone: the one that asks for the change. */
  private async change(result: ChangeResult['result'], stored: StoredGame, draft: Draft): Promise<ChangeResult> {
    const inPlay = isInPlay(draft.game) && !draft.deleted;
    if (inPlay && !draft.deviceId) throw new InvalidUpload('device_id');
    const deviceId = inPlay ? draft.deviceId! : '';
    await this.history.apply({ ...draft, number: stored.latestNumber + 1, deleted: draft.deleted ?? false, deviceId });
    return { ...(await this.state(draft.game.id, deviceId)), result };
  }

  private async unchanged(gameId: string, deviceId?: string): Promise<ChangeResult> {
    return { ...(await this.state(gameId, deviceId)), result: 'unchanged' };
  }

  private async state(gameId: string, deviceId?: string): Promise<Omit<ChangeResult, 'result'>> {
    const { current, control } = (await this.games.find(gameId))!;
    if (!deviceId || control.deviceId !== deviceId || !isInPlay(current.game)) return { game: current };
    return { game: current, control: { scorerNumber: control.scorerNumber, editCounter: control.editCounter } };
  }
}
