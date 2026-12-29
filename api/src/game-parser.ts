/**
 * Reads one game and applies the rules of HeartsCore (`Game` and `Round`).
 * It returns only the known fields, in one order, so that equal games give equal text.
 */
import type { GameDocument, Round } from './game';
import { isPlayerId, isUuid, isWholeNumber, list, record, requireThat } from './values';

const MIN_PLAYERS = 4;
const MAX_PLAYERS = 6;
const MAX_ROUNDS = 500;
const MAX_TARGET = 1000;
const HEARTS_IN_DECK = 13;
const STATUSES = new Set(['active', 'paused', 'finished', 'endedCounted', 'endedNoResult']);
/** The only form that Swift's `.iso8601` strategy writes. */
const TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/;

function time(value: unknown): string {
  requireThat(typeof value === 'string' && TIME.test(value), 'time');
  const date = new Date(value);
  // A date such as 30 February must not move to March.
  requireThat(!Number.isNaN(date.getTime()) && date.toISOString() === value.replace('Z', '.000Z'), 'time');
  return value;
}

function target(rules: unknown): number {
  const value = record(rules, 'target').target;
  requireThat(isWholeNumber(value, 1, MAX_TARGET), 'target');
  return value;
}

function seats(value: unknown): string[] {
  const players = list(value, 'players');
  requireThat(players.length >= MIN_PLAYERS && players.length <= MAX_PLAYERS, 'player_count');
  requireThat(players.every(isPlayerId) && new Set(players).size === players.length, 'players');
  return players as string[];
}

function hearts(value: unknown, players: readonly string[]): Record<string, number> {
  const entries = Object.entries(record(value, 'hearts')).sort(([a], [b]) => (a < b ? -1 : 1));
  let total = 0;
  for (const [player, count] of entries) {
    requireThat(players.includes(player) && isWholeNumber(count, 0, HEARTS_IN_DECK), 'hearts');
    total += count;
  }
  requireThat(total === HEARTS_IN_DECK, 'hearts');
  return Object.fromEntries(entries) as Record<string, number>;
}

function round(value: unknown, players: readonly string[]): Round {
  const fields = record(value, 'round');
  requireThat(isUuid(fields.id), 'round');
  const queenHolder = fields.queenHolder;
  requireThat(typeof queenHolder === 'string' && players.includes(queenHolder), 'queen_holder');
  return { id: fields.id, hearts: hearts(fields.hearts, players), queenHolder };
}

function rounds(value: unknown, players: readonly string[]): Round[] {
  const values = list(value, 'round');
  requireThat(values.length <= MAX_ROUNDS, 'round_count');
  const parsed = values.map((item) => round(item, players));
  requireThat(new Set(parsed.map((item) => item.id.toLowerCase())).size === parsed.length, 'duplicate_round');
  return parsed;
}

export function parseGame(value: unknown): GameDocument {
  const fields = record(value, 'game');
  requireThat(isUuid(fields.id), 'game_id');
  const rules = { target: target(fields.rules) };
  const players = seats(fields.players);
  requireThat(typeof fields.status === 'string' && STATUSES.has(fields.status), 'status');
  return {
    id: fields.id,
    rules,
    players,
    rounds: rounds(fields.rounds, players),
    status: fields.status,
    startedAt: time(fields.startedAt),
    updatedAt: time(fields.updatedAt),
    ...(fields.endedAt === undefined ? {} : { endedAt: time(fields.endedAt) }),
  };
}
