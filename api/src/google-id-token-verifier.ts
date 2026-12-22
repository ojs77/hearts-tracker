/**
 * Verifies a Google OpenID Connect ID token against Google's published keys.
 * Adapted from the owner's Padel app. It does not read the email claim.
 */
import type { ProviderIdentity } from './identity';

export class AuthenticationError extends Error {}

type VerifierOptions = Readonly<{
  clientId: string;
  fetch: (url: string) => Promise<Response>;
  now?: () => number;
}>;

type JwtClaims = Readonly<{
  iss: string;
  aud: string;
  sub: string;
  exp: number;
  iat?: number;
  nbf?: number;
  name?: unknown;
}>;

const GOOGLE_JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
const GOOGLE_ISSUERS = new Set(['accounts.google.com', 'https://accounts.google.com']);
const ONE_HOUR_MS = 60 * 60 * 1000;
const ONE_DAY_MS = 24 * ONE_HOUR_MS;
const MAX_NAME_LENGTH = 100;

function decodeBase64Url(segment: string): Uint8Array<ArrayBuffer> {
  if (!/^[A-Za-z0-9_-]+$/.test(segment)) throw new AuthenticationError();
  const padded = segment.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (segment.length % 4)) % 4);
  return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0));
}

function decodeRecord(segment: string): Record<string, unknown> {
  const value: unknown = JSON.parse(new TextDecoder().decode(decodeBase64Url(segment)));
  if (!isRecord(value)) throw new AuthenticationError();
  return value;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isOptionalTime(value: unknown): boolean {
  return value === undefined || Number.isFinite(value);
}

function readKeyId(header: Record<string, unknown>): string {
  if (header.alg !== 'RS256' || typeof header.kid !== 'string' || header.kid.length === 0) {
    throw new AuthenticationError();
  }
  return header.kid;
}

function readClaims(value: Record<string, unknown>): JwtClaims {
  if (
    typeof value.iss !== 'string' ||
    typeof value.aud !== 'string' ||
    typeof value.sub !== 'string' || value.sub.length === 0 ||
    !Number.isFinite(value.exp) ||
    !isOptionalTime(value.iat) ||
    !isOptionalTime(value.nbf)
  ) {
    throw new AuthenticationError();
  }
  return value as JwtClaims;
}

/** A name that looks like an email address is dropped, so no address is ever kept. */
function publicName(name: unknown): string | null {
  if (typeof name !== 'string' || name.includes('@')) return null;
  return name.trim().slice(0, MAX_NAME_LENGTH) || null;
}

function cacheLifetime(headers: Headers): number {
  const match = headers.get('cache-control')?.match(/max-age=(\d+)/i);
  if (!match) return ONE_HOUR_MS;
  return Math.min(Number(match[1]) * 1000, ONE_DAY_MS);
}

export class GoogleIdTokenVerifier {
  private keys = new Map<string, JsonWebKey>();
  private expiresAt = 0;
  private readonly now: () => number;

  constructor(private readonly options: VerifierOptions) {
    if (!options.clientId) throw new Error('GOOGLE_CLIENT_ID must be configured.');
    this.now = options.now ?? Date.now;
  }

  async verify(encodedToken: string): Promise<ProviderIdentity> {
    try {
      const parts = encodedToken.split('.');
      if (parts.length !== 3) throw new AuthenticationError();
      const keyId = readKeyId(decodeRecord(parts[0]));
      const claims = readClaims(decodeRecord(parts[1]));
      this.validateClaims(claims);
      const validSignature = await crypto.subtle.verify(
        { name: 'RSASSA-PKCS1-v1_5' },
        await this.importPublicKey(await this.keyFor(keyId)),
        decodeBase64Url(parts[2]),
        new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
      );
      if (!validSignature) throw new AuthenticationError();
      return { provider: 'google', subject: claims.sub, displayName: publicName(claims.name) };
    } catch {
      throw new AuthenticationError();
    }
  }

  private validateClaims(claims: JwtClaims): void {
    const seconds = this.now() / 1000;
    if (
      !GOOGLE_ISSUERS.has(claims.iss) ||
      claims.aud !== this.options.clientId ||
      claims.exp <= seconds ||
      (claims.nbf !== undefined && claims.nbf > seconds) ||
      (claims.iat !== undefined && claims.iat > seconds + 60)
    ) {
      throw new AuthenticationError();
    }
  }

  /** An unknown key ID forces one refresh, so a warm cache cannot hide key rotation. */
  private async keyFor(keyId: string): Promise<JsonWebKey> {
    if (this.now() >= this.expiresAt || !this.keys.has(keyId)) await this.refreshKeys();
    const key = this.keys.get(keyId);
    if (!key) throw new AuthenticationError();
    return key;
  }

  private async refreshKeys(): Promise<void> {
    const response = await this.options.fetch(GOOGLE_JWKS_URL);
    if (!response.ok) throw new AuthenticationError();
    const document: unknown = await response.json();
    if (!isRecord(document) || !Array.isArray(document.keys)) throw new AuthenticationError();
    const keys = new Map<string, JsonWebKey>();
    for (const key of document.keys) {
      if (isRecord(key) && key.kty === 'RSA' && key.alg === 'RS256' && key.use === 'sig' && typeof key.kid === 'string') {
        keys.set(key.kid, key as unknown as JsonWebKey);
      }
    }
    this.keys = keys;
    this.expiresAt = this.now() + cacheLifetime(response.headers);
  }

  private importPublicKey(key: JsonWebKey): Promise<CryptoKey> {
    return crypto.subtle.importKey('jwk', key, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  }
}
