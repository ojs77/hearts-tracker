import { Refusal } from './refusal';

/** Limits the requests of one IP address, without a database write for each request. */
export class RequestLimiter {
  constructor(private readonly limit: RateLimit) {}

  async check(request: Request): Promise<void> {
    // Cloudflare sets this header on every request from the internet.
    const address = request.headers.get('cf-connecting-ip');
    if (!address) return;
    const { success } = await this.limit.limit({ key: address });
    if (!success) throw new Refusal(429, 'too_many_requests', 60);
  }
}
