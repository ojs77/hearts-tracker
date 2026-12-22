import { AccountStore } from './account-store';
import { AuthenticationError, type GoogleIdTokenVerifier } from './google-id-token-verifier';
import { SessionStore } from './session-store';

const MAX_BODY_LENGTH = 8192;

function reply(status: number, body: unknown): Response {
  return Response.json(body, { status, headers: { 'cache-control': 'no-store' } });
}

const unauthorized = () => reply(401, { error: 'unauthorized' });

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
  ) {}

  async signIn(request: Request): Promise<Response> {
    try {
      const identity = await this.verifier().verify(await readIdToken(request));
      const account = await this.accounts.findOrCreate(identity);
      return reply(201, { sessionToken: await this.sessions.open(account.id), account });
    } catch (error) {
      if (error instanceof AuthenticationError) return unauthorized();
      throw error;
    }
  }

  async account(request: Request): Promise<Response> {
    const token = request.headers.get('authorization')?.match(/^Bearer ([A-Za-z0-9_-]{43})$/)?.[1];
    const accountId = token ? await this.sessions.resolve(token) : null;
    const account = accountId ? await this.accounts.find(accountId) : null;
    return account ? reply(200, { account }) : unauthorized();
  }
}
