-- The owner blocks an account by setting the time. See api/README.md.
ALTER TABLE accounts ADD COLUMN blocked_at_ms INTEGER;

-- Writes of one UTC day, for each account and, with the scope '*', for all accounts.
CREATE TABLE write_counts (
  day TEXT NOT NULL,
  scope TEXT NOT NULL,
  count INTEGER NOT NULL,
  PRIMARY KEY (day, scope)
);

-- "This is me": one player for an account, and one account for a player.
CREATE TABLE account_players (
  account_id TEXT PRIMARY KEY REFERENCES accounts(id),
  player_id TEXT NOT NULL UNIQUE REFERENCES players(id)
);

-- Append-only audit. It holds what is needed to undo a change.
CREATE TABLE player_link_events (
  account_id TEXT NOT NULL REFERENCES accounts(id),
  previous_player_id TEXT,
  player_id TEXT,
  created_at_ms INTEGER NOT NULL
);
