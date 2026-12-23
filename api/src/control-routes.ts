/** The HTTP side of claim and take-over. */
import type { ControlService } from './control-service';
import { InvalidUpload } from './game';
import type { Gatekeeper } from './gatekeeper';
import { Refusal } from './refusal';
import { reply } from './replies';
import { MAX_GAME_BYTES, readLimited, readObject } from './request-body';
import { DEVICE_ID, parseUpload } from './upload-parser';

function deviceIn(value: unknown): string {
  if (typeof value !== 'string' || !DEVICE_ID.test(value)) throw new Refusal(422, 'invalid_request');
  return value;
}

const queryDevice = (request: Request) => deviceIn(new URL(request.url).searchParams.get('deviceId'));

export class ControlRoutes {
  constructor(private readonly gatekeeper: Gatekeeper, private readonly service: ControlService) {}

  async state(request: Request, gameId: string): Promise<Response> {
    await this.gatekeeper.reader(request);
    return reply(200, await this.service.state(gameId, queryDevice(request)));
  }

  async claim(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const deviceId = deviceIn((await readObject(request)).deviceId);
    return reply(200, await this.service.claim(gameId, deviceId, accountId));
  }

  async cancel(request: Request, gameId: string): Promise<Response> {
    await this.gatekeeper.reader(request);
    const cancelled = await this.service.cancel(gameId, queryDevice(request));
    return reply(200, { result: cancelled ? 'cancelled' : 'unchanged' });
  }

  async handOver(request: Request, gameId: string): Promise<Response> {
    const accountId = await this.gatekeeper.writer(request);
    const text = await readLimited(request, MAX_GAME_BYTES);
    try {
      const upload = parseUpload(text);
      if (upload.game.id.toLowerCase() !== gameId.toLowerCase()) throw new InvalidUpload('game_id');
      const { claimId } = JSON.parse(text) as { claimId?: unknown };
      if (typeof claimId !== 'string') throw new Refusal(422, 'invalid_request');
      return reply(200, await this.service.handOver(upload, claimId, accountId));
    } catch (error) {
      if (error instanceof InvalidUpload) return reply(422, { error: 'invalid_game', reason: error.reason });
      throw error;
    }
  }
}
