-- Custom roles: permissions the owner defines for roles they create.
--
-- System roles (owner, manager, …) keep their built-in matrix in code. A custom
-- role has no matrix entry, so its permission set lives here and the auth flow
-- merges it into the access token exactly the way it merges the matrix.

CREATE TABLE IF NOT EXISTS role_permissions (
  tenant_id  TEXT NOT NULL,
  role_key   TEXT NOT NULL,
  permission TEXT NOT NULL,
  scope      TEXT NOT NULL DEFAULT 'all',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (tenant_id, role_key, permission)
);
