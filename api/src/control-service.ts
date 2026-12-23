/** Claim and take-over: which phone scores a game. The design, section 4. */
import type { Claim, ClaimStore } from './claim-store';
import type { Upload } from './game';
import type { GameStore, PublicGame, StoredGame } from './game-store';
import { Refusal } from './refusal';
import type { UploadResult, UploadService } from './upload-service';
import { retryOnTakenNumber } from './version-numbers';

export type ClaimResult =
  | Readonly<{ result: 'granted'; game: PublicGame; control: { scorerNumber: number; editCounter: number } }>
  | Readonly<{ result: 'waiting'; game: PublicGame; claim: { id: string } }>;

export type ControlState = Readonly<{
  controls: boolean;
  status: string;
  version: number;
  scorer: { playerId: string | null };
  /** The request that waits for the scoring phone. */
  claim: { id: string; playerId: string | null; yours: boolean } | null;
}>;

export type HandoverResult =
  | UploadResult
  /** `keptAside`: a repeat held more than the first send, and that is now a side version. */
  | Readonly<{ result: 'handedOver'; game: PublicGame; keptAside?: true }>;

const noClaim = () => new Refusal(409, 'no_claim');

export class ControlService {
  constructor(
    private readonly db: D1Database,
    private readonly games: GameStore,
    private readonly claims: ClaimStore,
    private readonly uploads: UploadService,
  ) {}

  /** A check by either phone. It keeps the request of the asking phone alive. */
  async state(gameId: string, deviceId: string): Promise<ControlState> {
    const stored = await this.existing(gameId);
    const claim = await this.claims.find(gameId);
    const pending = this.claims.isPending(claim) ? claim : null;
    const yours = pending?.deviceId === deviceId;
    if (yours) await this.claims.keepAlive(gameId);
    return {
      controls: stored.control.deviceId === deviceId,
      status: stored.current.game.status,
      version: stored.current.version,
      scorer: { playerId: await this.claims.scorerPlayer(gameId, stored.control.deviceId) },
      claim: pending && { id: pending.id, playerId: pending.playerId, yours },
    };
  }

  /** A paused game is given at once. A game in play waits for its scoring phone. */
  claim(gameId: string, deviceId: string, accountId: string): Promise<ClaimResult> {
    return retryOnTakenNumber(async () => {
      const stored = await this.existing(gameId);
      const { status } = stored.current.game;
      if (status !== 'active' && status !== 'paused') throw new Refusal(409, 'not_in_play');
      if (stored.control.deviceId === deviceId) return this.granted(gameId);
      if (status === 'paused') {
        await this.give(stored, deviceId, accountId);
        return this.granted(gameId);
      }
      const claim = await this.claims.find(gameId);
      const pending = this.claims.isPending(claim) ? claim : null;
      if (pending && pending.deviceId !== deviceId) throw new Refusal(409, 'claim_pending');
      const id = pending?.id ?? crypto.randomUUID();
      await this.claims.ask(gameId, id, deviceId, accountId);
      return { result: 'waiting', game: stored.current, claim: { id } };
    });
  }

  /** @returns Whether there was a request of this phone. */
  async cancel(gameId: string, deviceId: string): Promise<boolean> {
    const claim = await this.claims.find(gameId);
    if (!this.claims.isPending(claim) || claim.deviceId !== deviceId) return false;
    await this.claims.cancel(gameId);
    return true;
  }

  /**
   * The last upload of the scoring phone and the change of control, in one batch.
   * A phone that lost control already has its upload kept as a side version.
   */
  async handOver(upload: Upload, claimId: string, accountId: string): Promise<HandoverResult> {
    const gameId = upload.game.id;
    const result = await retryOnTakenNumber<HandoverResult | null>(async () => {
      const stored = await this.existing(gameId);
      const claim = await this.claims.find(gameId);
      if (claim?.id === claimId && claim.granted && claim.deviceId !== upload.deviceId) {
        return this.repeated(upload, accountId);
      }
      const { control, current } = stored;
      if (upload.deviceId !== control.deviceId || upload.scorerNumber !== control.scorerNumber) return null;
      if (claim?.id !== claimId || !this.claims.isPending(claim)) throw noClaim();
      const isSent = upload.editCounter > control.editCounter
        || JSON.stringify(upload.game) === JSON.stringify(current.game);
      if (!isSent) throw noClaim();
      await this.uploads.check(upload, stored);
      await this.give(stored, claim.deviceId, claim.accountId, claim, { upload, accountId });
      return { result: 'handedOver', game: (await this.existing(gameId)).current };
    });
    return result ?? this.uploads.save(upload, accountId);
  }

  /**
   * The handover has happened. The phone can have saved more since the first send, so the
   * upload is kept like any upload of a phone without control: nothing is discarded.
   */
  private async repeated(upload: Upload, accountId: string): Promise<HandoverResult> {
    const saved = await this.uploads.save(upload, accountId);
    const { current } = await this.existing(upload.game.id);
    return { result: 'handedOver', game: current, ...(saved.result === 'sideVersion' && { keptAside: true }) };
  }

  /** A new version, so that every other writer of this game reads again. The scorer number goes up. */
  private async give(
    stored: StoredGame,
    deviceId: string,
    accountId: string,
    claim?: Claim,
    last?: { upload: Upload; accountId: string },
  ): Promise<void> {
    const gameId = stored.current.game.id;
    const number = stored.latestNumber + 1;
    const version = last
      ? this.uploads.handoverVersion(last.upload, last.accountId, number)
      : this.games.copy(stored, accountId, number);
    await this.db.batch([
      ...version,
      this.games.passControl(gameId, number, deviceId),
      this.claims.grant(gameId, claim?.id ?? crypto.randomUUID(), deviceId, accountId),
    ]);
  }

  private async granted(gameId: string): Promise<ClaimResult> {
    const { current, control } = await this.existing(gameId);
    const { scorerNumber, editCounter } = control;
    return { result: 'granted', game: current, control: { scorerNumber, editCounter } };
  }

  private async existing(gameId: string): Promise<StoredGame> {
    const stored = await this.games.find(gameId);
    if (!stored) throw new Refusal(404, 'not_found');
    if (stored.deleted) throw new Refusal(409, 'deleted');
    return stored;
  }
}
