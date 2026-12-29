import { reply } from './replies';

/** A request that is not admitted. The entry point turns it into its reply. */
export class Refusal extends Error {
  constructor(
    private readonly status: number,
    private readonly code: string,
    private readonly retryAfterSeconds?: number,
    /** More fields of the reply, such as the current game. */
    private readonly details: object = {},
  ) {
    super(code);
  }

  response(): Response {
    const headers: Record<string, string> = {};
    if (this.retryAfterSeconds !== undefined) headers['retry-after'] = String(this.retryAfterSeconds);
    return reply(this.status, { error: this.code, ...this.details }, headers);
  }
}
