/** Reads the player records of an upload, with the name limit of HeartsCore (`PlayerRoster`). */
import type { PlayerRecord } from './game';
import { isPlayerId, list, record, requireThat } from './values';

const MAX_RECORDS = 100;
const MAX_NAME_LENGTH = 20;
/** Stops one visible character from being built of very many code points. */
const MAX_NAME_UNITS = 200;

/** HeartsCore counts visible characters, not code units. */
const length = (text: string) => [...new Intl.Segmenter().segment(text)].length;

/** Player names are public, so a name that looks like an email address is refused. */
function name(value: unknown): string {
  requireThat(typeof value === 'string' && !value.includes('@'), 'player_name');
  const trimmed = value.trim();
  requireThat(trimmed.length > 0 && trimmed.length <= MAX_NAME_UNITS, 'player_name');
  requireThat(length(trimmed) <= MAX_NAME_LENGTH, 'player_name');
  return trimmed;
}

function player(value: unknown): PlayerRecord {
  const fields = record(value, 'player_record');
  requireThat(isPlayerId(fields.id) && typeof fields.isRegular === 'boolean', 'player_record');
  return { id: fields.id, name: name(fields.name), isRegular: fields.isRegular };
}

export function parsePlayerRecords(value: unknown): PlayerRecord[] {
  const values = list(value, 'player_record');
  requireThat(values.length <= MAX_RECORDS, 'player_record');
  return values.map(player);
}
