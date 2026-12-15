-- Per-staff permission grants: extra access on top of a role.
--
-- A multitasking staff member can be granted permissions their role does not
-- carry (e.g. a counter who edits prices, a designer who views reports).
-- Grants are additive only — they never remove what the role already allows.
-- The Worker merges these into the effective permissions it puts in the access
-- token, so enforcement needs no extra DB lookup on hot paths.

CREATE TABLE IF NOT EXISTS user_grants (
  user_id    TEXT NOT NULL,
  permission TEXT NOT NULL,
  scope      TEXT NOT NULL DEFAULT 'all',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, permission)
);
