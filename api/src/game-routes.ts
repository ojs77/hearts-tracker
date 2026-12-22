/** The HTTP side of uploading and downloading games. */
import type { Authenticator } from './authenticator';
import { InvalidUpload } from './game';
import type { GameStore } from './game-store';
import type { PlayerStore } from './player-store';
import { notFound, reply, unauthorized } from './replies';
import { parseUpload } from './upload-parser';
import type { UploadService } from './upload-service';

/** Far above a game of 500 rounds. */
const MAX_UPLOAD_BYTES = 256 * 1024;

async function readLimited(request: Request): Promise<string | null> {
  if (Number(request.headers.get('content-length') ?? 0) > MAX_UPLOAD_BYTES) return null;
  const bytes = await request.arrayBuffer();
  return bytes.byteLength > MAX_UPLOAD_BYTES ? null : new TextDecoder().decode(bytes);
}

export class GameRoutes {
  constructor(
    private readonly authenticator: Authenticator,
    private readonly uploads: UploadService,
    private readonly games: GameStore,
    private readonly players: PlayerStore,
  ) {}

  async upload(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.authenticator.accountId(request);
    if (!accountId) return unauthorized();
    const text = await readLimited(request);
    if (text === null) return reply(413, { error: 'too_large' });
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

  /** Public. */
  async list(): Promise<Response> {
    return reply(200, { games: await this.games.list(), players: await this.players.all() });
  }

  /** Public. */
  async one(gameId: string): Promise<Response> {
    const stored = await this.games.find(gameId);
    if (!stored) return notFound();
    return reply(200, { game: stored.current, players: await this.players.find(stored.current.game.players) });
  }
}
