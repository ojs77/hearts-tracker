CREATE TABLE players (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  is_regular INTEGER NOT NULL,
  created_by TEXT NOT NULL REFERENCES accounts(id),
  created_at_ms INTEGER NOT NULL
);

-- The current state of a game: which version it shows and which phone controls it.
CREATE TABLE games (
  id TEXT PRIMARY KEY,
  version INTEGER NOT NULL,
  device_id TEXT NOT NULL,
  scorer_number INTEGER NOT NULL,
  edit_counter INTEGER NOT NULL
);

-- Append-only. A side version is an upload that did not change the game.
-- The unique number makes one of two uploads that arrive together try again.
CREATE TABLE game_versions (
  id TEXT PRIMARY KEY,
  game_id TEXT NOT NULL REFERENCES games(id),
  number INTEGER NOT NULL,
  side INTEGER NOT NULL CHECK (side IN (0, 1)),
  account_id TEXT NOT NULL REFERENCES accounts(id),
  device_id TEXT NOT NULL,
  scorer_number INTEGER NOT NULL,
  edit_counter INTEGER NOT NULL,
  schema_version INTEGER NOT NULL,
  document TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  UNIQUE (game_id, number)
);
