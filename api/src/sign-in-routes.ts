import { AccountStore } from './account-store';
import type { Gatekeeper } from './gatekeeper';
import { AuthenticationError, type GoogleIdTokenVerifier } from './google-id-token-verifier';
import { Refusal } from './refusal';
import { reply, unauthorized } from './replies';
import { SessionStore } from './session-store';

const MAX_BODY_LENGTH = 8192;

async function readIdToken(request: Request): Promise<string> {
  const text = await request.text();
  if (text.length > MAX_BODY_LENGTH) throw new AuthenticationError();
  try {
    const idToken = (JSON.parse(text) as { idToken?: unknown } | null)?.idToken;
    if (typeof idToken === 'string') return idToken;
  } catch {
    // Not JSON: refused below.
  }
  throw new AuthenticationError();
}

/** The HTTP side of signing in and checking the account. */
export class SignInRoutes {
  constructor(
    private readonly verifier: () => GoogleIdTokenVerifier,
    private readonly accounts: AccountStore,
    private readonly sessions: SessionStore,
    private readonly gatekeeper: Gatekeeper,
  ) {}

  async signIn(request: Request): Promise<Response> {
    try {
      const identity = await this.verifier().verify(await readIdToken(request));
      const account = await this.accounts.findOrCreate(identity);
      await this.gatekeeper.admitSignIn(account.id);
      return reply(201, { sessionToken: await this.sessions.open(account.id), account });
    } catch (error) {
      if (error instanceof AuthenticationError) return unauthorized();
      throw error;
    }
  }

  async account(request: Request): Promise<Response> {
    const account = await this.accounts.find(await this.gatekeeper.reader(request));
    if (!account) throw new Refusal(401, 'unauthorized');
    return reply(200, { account });
  }
}
