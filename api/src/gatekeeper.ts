/** Decides who may do what: a live session, no block, and room in the daily write limits. */
import type { AccountStore } from './account-store';
import type { Authenticator } from './authenticator';
import { Refusal } from './refusal';
import type { WriteLimiter } from './write-limiter';

export class Gatekeeper {
  constructor(
    private readonly authenticator: Authenticator,
    private readonly accounts: AccountStore,
    private readonly writes: WriteLimiter,
  ) {}

  /** The account of a signed-in request that reads its own data. */
  async reader(request: Request): Promise<string> {
    const accountId = await this.authenticator.accountId(request);
    if (!accountId) throw new Refusal(401, 'unauthorized');
    await this.checkNotBlocked(accountId);
    return accountId;
  }

  /** The account of a signed-in request that changes data. The write is counted. */
  async writer(request: Request): Promise<string> {
    const accountId = await this.reader(request);
    await this.writes.count(accountId);
    return accountId;
  }

  isAdministrator(accountId: string): Promise<boolean> {
    return this.accounts.isAdministrator(accountId);
  }

  /** Passes on the account of the owner, and refuses every other account. */
  async administrator(accountId: string): Promise<string> {
    if (!(await this.isAdministrator(accountId))) throw new Refusal(403, 'not_admin');
    return accountId;
  }

  /** A sign-in writes a session, so it is checked and counted like any write. */
  async admitSignIn(accountId: string): Promise<void> {
    await this.checkNotBlocked(accountId);
    await this.writes.count(accountId);
  }

  private async checkNotBlocked(accountId: string): Promise<void> {
    if (await this.accounts.isBlocked(accountId)) throw new Refusal(403, 'blocked');
  }
}
