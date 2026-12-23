-- The owner sets this by SQL. Only the owner restores deleted games. See api/README.md.
ALTER TABLE accounts ADD COLUMN is_admin INTEGER NOT NULL DEFAULT 0;

ALTER TABLE games ADD COLUMN deleted INTEGER NOT NULL DEFAULT 0;

-- How a version was made: upload, correction, delete, restore or use.
ALTER TABLE game_versions ADD COLUMN kind TEXT NOT NULL DEFAULT 'upload';
-- The version that a correction named. It recognises a correction that is sent again.
ALTER TABLE game_versions ADD COLUMN base_version INTEGER;

-- Games keep their player IDs. A merge only says that one player counts as another.
-- Rows are never removed, so they are also the audit.
CREATE TABLE player_merges (
  id TEXT PRIMARY KEY,
  from_id TEXT NOT NULL REFERENCES players(id),
  into_id TEXT NOT NULL REFERENCES players(id),
  -- The account whose link moved with the merge.
  moved_account_id TEXT REFERENCES accounts(id),
  created_by TEXT NOT NULL REFERENCES accounts(id),
  created_at_ms INTEGER NOT NULL,
  undone_by TEXT REFERENCES accounts(id),
  undone_at_ms INTEGER
);

CREATE UNIQUE INDEX idx_player_merges_from ON player_merges(from_id) WHERE undone_at_ms IS NULL;
