/** The HTTP side of "This is me". */
import type { AccountStore } from './account-store';
import type { Gatekeeper } from './gatekeeper';
import type { MergeStore } from './merge-store';
import type { PlayerLinkStore } from './player-link-store';
import type { PlayerStore } from './player-store';
import { Refusal } from './refusal';
import { reply } from './replies';
import { isPlayerId } from './values';

const MAX_BODY_LENGTH = 1024;

async function readPlayerId(request: Request): Promise<string> {
  const text = await request.text();
  try {
    const playerId = text.length <= MAX_BODY_LENGTH && (JSON.parse(text) as { playerId?: unknown } | null)?.playerId;
    if (isPlayerId(playerId)) return playerId;
  } catch {
    // Not JSON: refused below.
  }
  throw new Refusal(422, 'invalid_request');
}

export class PlayerLinkRoutes {
  constructor(
    private readonly gatekeeper: Gatekeeper,
    private readonly links: PlayerLinkStore,
    private readonly players: PlayerStore,
    private readonly accounts: AccountStore,
    private readonly merges: MergeStore,
  ) {}

  async link(request: Request): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const playerId = await readPlayerId(request);
    if ((await this.players.find([playerId])).length === 0) throw new Refusal(404, 'unknown_player');
    if (await this.merges.isMerged(playerId)) throw new Refusal(409, 'player_merged');
    await this.links.link(accountId, playerId);
    return this.account(accountId);
  }

  async unlink(request: Request): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    await this.links.unlink(accountId);
    return this.account(accountId);
  }

  private async account(accountId: string): Promise<Response> {
    return reply(200, { account: await this.accounts.find(accountId) });
  }
}
