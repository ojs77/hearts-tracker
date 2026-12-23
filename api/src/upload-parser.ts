import { InvalidUpload, SCHEMA_VERSION, type Upload } from './game';
import { parseGame } from './game-parser';
import { parsePlayerRecords } from './player-record-parser';
import { isWholeNumber, record, requireThat } from './values';

export const DEVICE_ID = /^[A-Za-z0-9-]{8,64}$/;

function json(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    throw new InvalidUpload('body');
  }
}

export function parseUpload(text: string): Upload {
  const fields = record(json(text), 'body');
  // Read first: a newer form of the game can look wrong to these checks.
  requireThat(fields.schemaVersion === SCHEMA_VERSION, 'schema_version');
  const { deviceId, scorerNumber, editCounter } = fields;
  requireThat(typeof deviceId === 'string' && DEVICE_ID.test(deviceId), 'device_id');
  requireThat(isWholeNumber(scorerNumber, 0, Number.MAX_SAFE_INTEGER), 'scorer_number');
  requireThat(isWholeNumber(editCounter, 0, Number.MAX_SAFE_INTEGER), 'edit_counter');
  return {
    deviceId,
    scorerNumber,
    editCounter,
    schemaVersion: SCHEMA_VERSION,
    game: parseGame(fields.game),
    players: parsePlayerRecords(fields.players),
  };
}
