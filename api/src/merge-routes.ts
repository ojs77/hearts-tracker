/** The HTTP side of merging players. */
import type { Gatekeeper } from './gatekeeper';
import type { MergeStore } from './merge-store';
import type { PlayerStore } from './player-store';
import { Refusal } from './refusal';
import { reply } from './replies';
import { readObject } from './request-body';
import { isPlayerId } from './values';

export class MergeRoutes {
  constructor(
    private readonly gatekeeper: Gatekeeper,
    private readonly merges: MergeStore,
    private readonly players: PlayerStore,
  ) {}

  async merge(request: Request): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const { from, into } = await readObject(request);
    if (!isPlayerId(from) || !isPlayerId(into) || from === into) throw new Refusal(422, 'invalid_request');
    if ((await this.players.find([from, into])).length !== 2) throw new Refusal(404, 'unknown_player');
    const { merge, isNew } = await this.merges.merge(from, into, accountId);
    return reply(isNew ? 201 : 200, { result: isNew ? 'merged' : 'unchanged', merge });
  }

  async undo(request: Request, mergeId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const { merge, undone } = await this.merges.undo(mergeId, accountId);
    return reply(200, { result: undone ? 'undone' : 'unchanged', merge });
  }
}
