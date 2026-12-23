/** The HTTP side of the history of a game. */
import type { HistoryStore, Version } from './history-store';
import type { GameStore } from './game-store';
import type { Gatekeeper } from './gatekeeper';
import type { ChangeResult, HistoryService } from './history-service';
import { InvalidUpload, SCHEMA_VERSION } from './game';
import { parseGame } from './game-parser';
import { Refusal } from './refusal';
import { notFound, reply } from './replies';
import { MAX_GAME_BYTES, readObject } from './request-body';
import { DEVICE_ID } from './upload-parser';
import { isWholeNumber, requireThat, type JsonRecord } from './values';

function namedVersion(fields: JsonRecord): number {
  if (!isWholeNumber(fields.version, 1, Number.MAX_SAFE_INTEGER)) throw new Refusal(422, 'invalid_request');
  return fields.version;
}

function optionalDevice(fields: JsonRecord): string | undefined {
  const { deviceId } = fields;
  if (deviceId === undefined) return undefined;
  requireThat(typeof deviceId === 'string' && DEVICE_ID.test(deviceId), 'device_id');
  return deviceId;
}

/** Turns a game that can never be saved into its reply. */
async function answer(work: () => Promise<ChangeResult>): Promise<Response> {
  try {
    return reply(200, await work());
  } catch (error) {
    if (error instanceof InvalidUpload) return reply(422, { error: 'invalid_game', reason: error.reason });
    throw error;
  }
}

export class HistoryRoutes {
  constructor(
    private readonly gatekeeper: Gatekeeper,
    private readonly service: HistoryService,
    private readonly games: GameStore,
    private readonly history: HistoryStore,
  ) {}

  async correct(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const fields = await readObject(request, MAX_GAME_BYTES);
    const version = namedVersion(fields);
    return answer(() => {
      requireThat(fields.schemaVersion === SCHEMA_VERSION, 'schema_version');
      const game = parseGame(fields.game);
      requireThat(game.id.toLowerCase() === gameId.toLowerCase(), 'game_id');
      return this.service.correct(gameId, { version, game, deviceId: optionalDevice(fields) }, accountId);
    });
  }

  async delete(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const version = namedVersion(await readObject(request));
    return answer(() => this.service.delete(gameId, version, accountId));
  }

  async restore(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.administrator(await this.gatekeeper.writer(request));
    return answer(() => this.service.restore(gameId, accountId));
  }

  async use(request: Request, gameId: string, versionId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const fields = await readObject(request);
    const version = namedVersion(fields);
    return answer(() => this.service.use(gameId, versionId, version, accountId, optionalDevice(fields)));
  }

  /** For signed-in people: the authors are players, never account data. */
  async versions(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.reader(request);
    const stored = await this.games.find(gameId);
    if (!stored) return notFound();
    const { version } = stored.current;
    const show = (entry: Version) => ({
      id: entry.id,
      number: entry.number,
      kind: entry.kind,
      side: entry.side,
      current: entry.number === version,
      createdAt: new Date(entry.createdAtMs).toISOString().replace(/\.\d{3}Z$/, 'Z'),
      author: { playerId: entry.authorPlayerId, you: entry.accountId === accountId },
      schemaVersion: entry.schemaVersion,
      game: entry.game,
    });
    return reply(200, {
      version,
      deleted: stored.deleted,
      canRestore: await this.gatekeeper.isAdministrator(accountId),
      versions: (await this.history.list(gameId)).map(show),
    });
  }

  /** The games that the owner can restore. */
  async deleted(request: Request): Promise<Response> {
    await this.gatekeeper.administrator(await this.gatekeeper.reader(request));
    return reply(200, { games: await this.games.listDeleted() });
  }
}
