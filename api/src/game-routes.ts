/** The HTTP side of uploading and downloading games. */
import { InvalidUpload } from './game';
import type { GameStore } from './game-store';
import type { Gatekeeper } from './gatekeeper';
import type { PlayerStore } from './player-store';
import { toLastPlayer } from './merge-map';
import type { MergeStore } from './merge-store';
import { notFound, reply } from './replies';
import { MAX_GAME_BYTES, readLimited } from './request-body';
import { parseUpload } from './upload-parser';
import type { UploadService } from './upload-service';


export class GameRoutes {
  constructor(
    private readonly gatekeeper: Gatekeeper,
    private readonly uploads: UploadService,
    private readonly games: GameStore,
    private readonly players: PlayerStore,
    private readonly merges: MergeStore,
  ) {}

  async upload(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const text = await readLimited(request, MAX_GAME_BYTES);
    try {
      const upload = parseUpload(text);
      if (upload.game.id.toLowerCase() !== gameId.toLowerCase()) throw new InvalidUpload('game_id');
      const saved = await this.uploads.save(upload, accountId);
      return reply(saved.result === 'created' ? 201 : 200, saved);
    } catch (error) {
      if (error instanceof InvalidUpload) return reply(422, { error: 'invalid_game', reason: error.reason });
      throw error;
    }
  }

  /** Public. `merges` and `deletedGameIds` are there only when they are not empty. */
  async list(): Promise<Response> {
    const merges = toLastPlayer(await this.merges.active());
    const deletedGameIds = (await this.games.listDeleted()).map((game) => game.id);
    return reply(200, {
      games: await this.games.list(),
      players: await this.players.all(),
      ...(merges.length > 0 && { merges }),
      ...(deletedGameIds.length > 0 && { deletedGameIds }),
    });
  }

  /** Public. */
  async one(gameId: string): Promise<Response> {
    const stored = await this.games.find(gameId);
    if (!stored || stored.deleted) return notFound();
    const { players } = stored.current.game;
    const merges = toLastPlayer(await this.merges.active()).filter((merge) => players.includes(merge.from));
    return reply(200, {
      game: stored.current,
      players: await this.players.find([...players, ...merges.map((merge) => merge.into)]),
      ...(merges.length > 0 && { merges }),
    });
  }
}
