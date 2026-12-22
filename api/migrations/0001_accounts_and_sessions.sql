-- An account is a provider and its subject. No email address is stored.
CREATE TABLE accounts (
  id TEXT PRIMARY KEY,
  provider TEXT NOT NULL,
  subject TEXT NOT NULL,
  display_name TEXT,
  created_at_ms INTEGER NOT NULL,
  UNIQUE (provider, subject)
);

-- Only the SHA-256 hash of the random session token is stored.
CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  created_at_ms INTEGER NOT NULL,
  idle_expires_ms INTEGER NOT NULL,
  absolute_expires_ms INTEGER NOT NULL,
  CHECK (idle_expires_ms <= absolute_expires_ms)
);

CREATE INDEX idx_sessions_account ON sessions(account_id);
