/** Stands in for Google: signs ID tokens and serves the matching public key. */
const RSA = { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' };

function base64Url(data: ArrayBuffer | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : new Uint8Array(data);
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

export class FakeGoogle {
  private constructor(private readonly keys: CryptoKeyPair, private readonly forger: CryptoKeyPair) {}

  static async create(): Promise<FakeGoogle> {
    const generate = async () => (await crypto.subtle.generateKey(RSA, true, ['sign', 'verify'])) as CryptoKeyPair;
    return new FakeGoogle(await generate(), await generate());
  }

  async certificates(): Promise<Response> {
    const key = (await crypto.subtle.exportKey('jwk', this.keys.publicKey)) as JsonWebKey;
    return Response.json({ keys: [{ ...key, kid: 'key-1', alg: 'RS256', use: 'sig' }] });
  }

  idToken(claims: Record<string, unknown> = {}): Promise<string> {
    return this.sign(this.keys.privateKey, claims);
  }

  forgedIdToken(): Promise<string> {
    return this.sign(this.forger.privateKey, {});
  }

  private async sign(key: CryptoKey, claims: Record<string, unknown>): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    const payload = {
      iss: 'https://accounts.google.com',
      aud: 'test-client.invalid',
      sub: 'subject-1',
      iat: now,
      exp: now + 3600,
      email: 'person@example.com',
      email_verified: true,
      name: 'Test Player',
      ...claims,
    };
    const body = `${base64Url(JSON.stringify({ alg: 'RS256', kid: 'key-1' }))}.${base64Url(JSON.stringify(payload))}`;
    const signature = await crypto.subtle.sign(RSA.name, key, new TextEncoder().encode(body));
    return `${body}.${base64Url(signature)}`;
  }
}
