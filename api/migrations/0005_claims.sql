-- The phone that asks to take over a game, or that was last given it. One row for each game.
CREATE TABLE game_claims (
  game_id TEXT PRIMARY KEY REFERENCES games(id),
  id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  account_id TEXT NOT NULL REFERENCES accounts(id),
  -- The request lives only while its phone still asks.
  asked_at_ms INTEGER NOT NULL,
  granted_at_ms INTEGER
);
