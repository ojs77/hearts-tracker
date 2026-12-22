import { AccountStore } from './account-store';
import { Authenticator } from './authenticator';
import { GameRoutes } from './game-routes';
import { GameStore } from './game-store';
import { GoogleIdTokenVerifier } from './google-id-token-verifier';
import { PlayerStore } from './player-store';
import { notFound } from './replies';
import { SessionStore } from './session-store';
import { SignInRoutes } from './sign-in-routes';
import { UploadService } from './upload-service';

export interface Env {
  DB: D1Database;
  /** The iOS OAuth client ID. Set it as a Worker secret, not in a file. */
  GOOGLE_CLIENT_ID: string;
}

// Kept for the life of the isolate, so that Google's keys are cached.
let verifier: GoogleIdTokenVerifier | undefined;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const sessions = new SessionStore(env.DB);
    const authenticator = new Authenticator(sessions);
    const signIn = new SignInRoutes(
      () => (verifier ??= new GoogleIdTokenVerifier({ clientId: env.GOOGLE_CLIENT_ID, fetch: (url) => fetch(url) })),
      new AccountStore(env.DB),
      sessions,
      authenticator,
    );
    const gameStore = new GameStore(env.DB);
    const players = new PlayerStore(env.DB);
    const games = new GameRoutes(authenticator, new UploadService(env.DB, gameStore, players), gameStore, players);

    const route = `${request.method} ${new URL(request.url).pathname}`;
    if (route === 'POST /v1/session') return signIn.signIn(request);
    if (route === 'GET /v1/account') return signIn.account(request);
    if (route === 'GET /v1/games') return games.list();
    const [, method, gameId] = route.match(/^(GET|PUT) \/v1\/games\/([0-9a-fA-F-]{36})$/) ?? [];
    if (method === 'GET') return games.one(gameId);
    if (method === 'PUT') return games.upload(request, gameId);
    return notFound();
  },
};
