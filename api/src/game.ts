/** The shapes that HeartsCore writes, and the upload that carries them. */
export const SCHEMA_VERSION = 1;

export type Round = Readonly<{ id: string; hearts: Readonly<Record<string, number>>; queenHolder: string }>;

export type GameDocument = Readonly<{
  id: string;
  rules: Readonly<{ target: number }>;
  players: readonly string[];
  rounds: readonly Round[];
  status: string;
  startedAt: string;
  updatedAt: string;
  endedAt?: string;
}>;

export type PlayerRecord = Readonly<{ id: string; name: string; isRegular: boolean }>;

export type Upload = Readonly<{
  deviceId: string;
  scorerNumber: number;
  editCounter: number;
  schemaVersion: number;
  game: GameDocument;
  players: readonly PlayerRecord[];
}>;

/** An upload that can never be saved. The reason is a fixed code. */
export class InvalidUpload extends Error {
  constructor(readonly reason: string) {
    super(reason);
  }
}
