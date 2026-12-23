/** Game documents in the form that HeartsCore writes to a game file (schema version 1). */
export type Round = { id: string; hearts: Record<string, number>; queenHolder: string };

export type Game = {
  id: string;
  rules: { target: number };
  players: string[];
  rounds: Round[];
  status: string;
  startedAt: string;
  updatedAt: string;
  endedAt?: string;
};

export type Upload = {
  deviceId: string;
  scorerNumber: number;
  editCounter: number;
  schemaVersion: number;
  game: Game;
  players: { id: string; name: string; isRegular: boolean }[];
};

export const PHONE_A = 'DEVICE-A-0000-0001';
export const PHONE_B = 'DEVICE-B-0000-0002';

const PLAYER_NAMES = ['North', 'East', 'South', 'West', 'Fifth', 'Sixth', 'Seventh'];

export const playerId = (seat: number) => `00000000-0000-4000-8000-00000000000${seat + 1}`;

export const players = (count = 4) =>
  Array.from({ length: count }, (_, seat) => ({ id: playerId(seat), name: PLAYER_NAMES[seat], isRegular: true }));

export function round(number: number, hearts: Record<string, number> = { [playerId(0)]: 13 }): Round {
  return {
    id: `11111111-0000-4000-8000-${String(number).padStart(12, '0')}`,
    hearts,
    queenHolder: playerId(1),
  };
}

export function game(changes: Partial<Game> = {}): Game {
  return {
    id: 'B0B42781-60BE-47D1-A409-D412E0B1B9D7',
    rules: { target: 100 },
    players: players().map((player) => player.id),
    rounds: [],
    status: 'active',
    startedAt: '2026-12-22T19:00:00Z',
    updatedAt: '2026-12-22T19:00:00Z',
    ...changes,
  };
}

export function upload(changes: Partial<Upload> = {}): Upload {
  return {
    deviceId: PHONE_A,
    scorerNumber: 0,
    editCounter: 1,
    schemaVersion: 1,
    game: game(),
    players: players(),
    ...changes,
  };
}
