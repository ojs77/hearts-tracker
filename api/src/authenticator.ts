import type { SessionStore } from './session-store';

/** Finds the account behind the bearer token of a request. */
export class Authenticator {
  constructor(private readonly sessions: SessionStore) {}

  async accountId(request: Request): Promise<string | null> {
    const token = request.headers.get('authorization')?.match(/^Bearer ([A-Za-z0-9_-]{43})$/)?.[1];
    return token ? this.sessions.resolve(token) : null;
  }
}
