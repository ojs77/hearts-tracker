/** Reads the body of a request, up to a size limit. */
import { Refusal } from './refusal';
import type { JsonRecord } from './values';

/** Far above a game of 500 rounds. */
export const MAX_GAME_BYTES = 256 * 1024;

export async function readLimited(request: Request, maxBytes: number): Promise<string> {
  const tooLarge = new Refusal(413, 'too_large');
  if (Number(request.headers.get('content-length') ?? 0) > maxBytes) throw tooLarge;
  const bytes = await request.arrayBuffer();
  if (bytes.byteLength > maxBytes) throw tooLarge;
  return new TextDecoder().decode(bytes);
}

/** A JSON object, or `invalid_request`. */
export async function readObject(request: Request, maxBytes = 1024): Promise<JsonRecord> {
  const text = await readLimited(request, maxBytes);
  try {
    const value: unknown = JSON.parse(text);
    if (typeof value === 'object' && value !== null && !Array.isArray(value)) return value as JsonRecord;
  } catch {
    // Not JSON: refused below.
  }
  throw new Refusal(422, 'invalid_request');
}
