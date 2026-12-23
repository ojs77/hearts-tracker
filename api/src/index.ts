import { AccountStore } from './account-store';
import { ClaimStore } from './claim-store';
import { ControlRoutes } from './control-routes';
import { ControlService } from './control-service';
import { Authenticator } from './authenticator';
import { GameRoutes } from './game-routes';
import { GameStore } from './game-store';
import { Gatekeeper } from './gatekeeper';
import { GoogleIdTokenVerifier } from './google-id-token-verifier';
import { HistoryRoutes } from './history-routes';
import { HistoryService } from './history-service';
import { HistoryStore } from './history-store';
import { MergeRoutes } from './merge-routes';
import { MergeStore } from './merge-store';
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
  const merges = new MergeStore(env.DB);
  const uploads = new UploadService(env.DB, gameStore, players);
  const games = new GameRoutes(gatekeeper, uploads, gameStore, players, merges);
  const claims = new ClaimStore(env.DB);
  const control = new ControlRoutes(gatekeeper, new ControlService(env.DB, gameStore, claims, uploads));
  const links = new PlayerLinkRoutes(gatekeeper, new PlayerLinkStore(env.DB), players, accounts, merges);
  const historyStore = new HistoryStore(env.DB);
  const historyService = new HistoryService(gameStore, historyStore, players);
  const history = new HistoryRoutes(gatekeeper, historyService, gameStore, historyStore);
  const merging = new MergeRoutes(gatekeeper, merges, players);

  const route = `${request.method} ${new URL(request.url).pathname}`;
  if (route === 'POST /v1/session') return signIn.signIn(request);
  if (route === 'GET /v1/account') return signIn.account(request);
  if (route === 'PUT /v1/account/player') return links.link(request);
  if (route === 'DELETE /v1/account/player') return links.unlink(request);
  if (route === 'GET /v1/games') return games.list();
  if (route === 'GET /v1/deleted-games') return history.deleted(request);
  if (route === 'POST /v1/merges') return merging.merge(request);
  const [, mergeId] = route.match(/^POST \/v1\/merges\/([0-9a-fA-F-]{36})\/undo$/) ?? [];
  if (mergeId) return merging.undo(request, mergeId);
  const [, action, changedId] =
    route.match(/^(GET|POST) \/v1\/games\/([0-9a-fA-F-]{36})\/(?:versions|corrections|delete|restore)$/) ?? [];
  if (changedId) {
    const last = route.slice(route.lastIndexOf('/') + 1);
    if (action === 'GET') return last === 'versions' ? history.versions(request, changedId) : notFound();
    if (last === 'corrections') return history.correct(request, changedId);
    if (last === 'delete') return history.delete(request, changedId);
    if (last === 'restore') return history.restore(request, changedId);
  }
  const [, controlled, part] =
    route.match(/^(?:GET|POST|DELETE) \/v1\/games\/([0-9a-fA-F-]{36})\/(control|claim|handover)$/) ?? [];
  if (controlled) {
    const call = `${request.method} ${part}`;
    if (call === 'GET control') return control.state(request, controlled);
    if (call === 'POST claim') return control.claim(request, controlled);
    if (call === 'DELETE claim') return control.cancel(request, controlled);
    if (call === 'POST handover') return control.handOver(request, controlled);
    return notFound();
  }
  const [, usedGameId, versionId] =
    route.match(/^POST \/v1\/games\/([0-9a-fA-F-]{36})\/versions\/([0-9a-fA-F-]{36})\/use$/) ?? [];
  if (versionId) return history.use(request, usedGameId, versionId);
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
