import { AccountStore } from './account-store';
import { Authenticator } from './authenticator';
import { GameRoutes } from './game-routes';
import { GameStore } from './game-store';
import { Gatekeeper } from './gatekeeper';
import { GoogleIdTokenVerifier } from './google-id-token-verifier';
import { PlayerLinkRoutes } from './player-link-routes';
import { PlayerLinkStore } from './player-link-store';
import { PlayerStore } from './player-store';
import { Refusal } from './refusal';
import { RequestLimiter } from './request-limiter';
import { notFound } from './replies';
import { SessionStore } from './session-store';
import { SignInRoutes } from './sign-in-routes';
import { UploadService } from './upload-service';
import { WriteLimiter } from './write-limiter';

export interface Env {
  DB: D1Database;
  /** The iOS OAuth client ID. Set it as a Worker secret, not in a file. */
  GOOGLE_CLIENT_ID: string;
  /** Writes for each UTC day, for one account and for all accounts. */
  WRITE_LIMIT_ACCOUNT: string;
  WRITE_LIMIT_TOTAL: string;
  /** Requests for each IP address. */
  REQUEST_LIMITER: RateLimit;
}

// Kept for the life of the isolate, so that Google's keys are cached.
let verifier: GoogleIdTokenVerifier | undefined;

async function route(request: Request, env: Env): Promise<Response> {
  const accounts = new AccountStore(env.DB);
  const sessions = new SessionStore(env.DB);
  const limits = { account: Number(env.WRITE_LIMIT_ACCOUNT), total: Number(env.WRITE_LIMIT_TOTAL) };
  const gatekeeper = new Gatekeeper(new Authenticator(sessions), accounts, new WriteLimiter(env.DB, limits));
  const signIn = new SignInRoutes(
    () => (verifier ??= new GoogleIdTokenVerifier({ clientId: env.GOOGLE_CLIENT_ID, fetch: (url) => fetch(url) })),
    accounts,
    sessions,
    gatekeeper,
  );
  const gameStore = new GameStore(env.DB);
  const players = new PlayerStore(env.DB);
  const games = new GameRoutes(gatekeeper, new UploadService(env.DB, gameStore, players), gameStore, players);
  const links = new PlayerLinkRoutes(gatekeeper, new PlayerLinkStore(env.DB), players, accounts);

  const route = `${request.method} ${new URL(request.url).pathname}`;
  if (route === 'POST /v1/session') return signIn.signIn(request);
  if (route === 'GET /v1/account') return signIn.account(request);
  if (route === 'PUT /v1/account/player') return links.link(request);
  if (route === 'DELETE /v1/account/player') return links.unlink(request);
  if (route === 'GET /v1/games') return games.list();
  const [, method, gameId] = route.match(/^(GET|PUT) \/v1\/games\/([0-9a-fA-F-]{36})$/) ?? [];
  if (method === 'GET') return games.one(gameId);
  if (method === 'PUT') return games.upload(request, gameId);
  return notFound();
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      await new RequestLimiter(env.REQUEST_LIMITER).check(request);
      return await route(request, env);
    } catch (error) {
      if (error instanceof Refusal) return error.response();
      throw error;
    }
  },
};
