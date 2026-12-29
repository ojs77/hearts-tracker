/** Checks of single values in untrusted JSON. */
import { InvalidUpload } from './game';

export type JsonRecord = Record<string, unknown>;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PLAYER_ID = /^[A-Za-z0-9-]{1,64}$/;

export const isUuid = (value: unknown): value is string => typeof value === 'string' && UUID.test(value);

export const isPlayerId = (value: unknown): value is string => typeof value === 'string' && PLAYER_ID.test(value);

export const isWholeNumber = (value: unknown, from: number, to: number): value is number =>
  Number.isSafeInteger(value) && (value as number) >= from && (value as number) <= to;

export function requireThat(condition: boolean, reason: string): asserts condition {
  if (!condition) throw new InvalidUpload(reason);
}

export function record(value: unknown, reason: string): JsonRecord {
  requireThat(typeof value === 'object' && value !== null && !Array.isArray(value), reason);
  return value as JsonRecord;
}

export function list(value: unknown, reason: string): unknown[] {
  requireThat(Array.isArray(value), reason);
  return value;
}
