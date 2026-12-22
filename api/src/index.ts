import { AccountStore } from './account-store';
import { GoogleIdTokenVerifier } from './google-id-token-verifier';
import { SessionStore } from './session-store';
import { SignInRoutes } from './sign-in-routes';

export interface Env {
  DB: D1Database;
  /** The iOS OAuth client ID. Set it as a Worker secret, not in a file. */
  GOOGLE_CLIENT_ID: string;
}

// Kept for the life of the isolate, so that Google's keys are cached.
let verifier: GoogleIdTokenVerifier | undefined;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const routes = new SignInRoutes(
      () => (verifier ??= new GoogleIdTokenVerifier({ clientId: env.GOOGLE_CLIENT_ID, fetch: (url) => fetch(url) })),
      new AccountStore(env.DB),
      new SessionStore(env.DB),
    );
    const route = `${request.method} ${new URL(request.url).pathname}`;
    if (route === 'POST /v1/session') return routes.signIn(request);
    if (route === 'GET /v1/account') return routes.account(request);
    return new Response(null, { status: 404 });
  },
};
