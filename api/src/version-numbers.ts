/** Two writers can take the same version number. The loser reads again and tries again. */
const MAX_TRIES = 5;

/** A second creation of one game fails on `games.id` in the same way. */
const isTakenNumber = (error: unknown) => /UNIQUE constraint failed: (game_versions|games)\./.test(String(error));

export async function retryOnTakenNumber<T>(attempt: () => Promise<T>): Promise<T> {
  for (let tries = 1; ; tries++) {
    try {
      return await attempt();
    } catch (error) {
      // Each try loses only to a write that was saved, so a few tries are enough.
      if (tries === MAX_TRIES || !isTakenNumber(error)) throw error;
    }
  }
}
