/** The upload rules of the design, section 3, without any storage. */
import type { Upload } from './game';

export type Control = Readonly<{ deviceId: string; scorerNumber: number; editCounter: number }>;

export type Decision = 'create' | 'accept' | 'unchanged' | 'side';

/** @param control Who controls the stored game, or null when the game is new. */
export function decide(control: Control | null, upload: Upload): Decision {
  if (!control) return 'create';
  if (upload.deviceId !== control.deviceId || upload.scorerNumber !== control.scorerNumber) return 'side';
  return upload.editCounter > control.editCounter ? 'accept' : 'unchanged';
}
