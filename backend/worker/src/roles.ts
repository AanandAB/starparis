/**
 * Roles: the system roles plus the owner's own custom roles.
 *
 * A custom role carries its own permission set (role_permissions), which the
 * auth flow merges into the access token exactly like a system role's matrix.
 * System roles are immutable here — the owner edits only what they created.
 */
import { z } from 'zod';
import { DEFAULT_ROLE_PERMISSIONS } from './policy';
import type { Env } from './types';

export interface RoleWithPermissions {
  role_key: string;
  name: string;
  is_system: boolean;
  permissions: Record<string, string>;
}

export interface RoleResult {
  ok: boolean;
  code?: string;
  message?: string;
  role?: RoleWithPermissions;
}

const SCOPE_VALUES = ['own', 'team', 'branch', 'all'] as const;

const permissionsSchema = z.record(z.string().min(2).max(40), z.enum(SCOPE_VALUES));

export const createRoleSchema = z.object({
  name: z.string().trim().min(2).max(40),
  permissions: permissionsSchema.optional(),
});

export const updateRoleSchema = z.object({
  name: z.string().trim().min(2).max(40).optional(),
  permissions: permissionsSchema.optional(),
});

const SYSTEM_ROLE_NAMES: Record<string, string> = {
  owner: 'Owner',
  manager: 'Manager',
  counter: 'Sales / Counter',
  designer: 'Designer',
  operator: 'Operator',
  accountant: 'Accountant',
  vendor_coordinator: 'Vendor Coordinator',
  driver: 'Driver',
};

function slugify(name: string): string {
  return (
    name
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '_')
      .replace(/^_+|_+$/g, '') || 'role'
  );
}

/** Every role (system + custom) with its effective permission set. */
export async function listRoles(
  env: Env,
  tenantId: string,
): Promise<RoleWithPermissions[]> {
  const roles: RoleWithPermissions[] = [];
  for (const [key, perms] of Object.entries(DEFAULT_ROLE_PERMISSIONS)) {
    roles.push({
      role_key: key,
      name: SYSTEM_ROLE_NAMES[key] ?? key,
      is_system: true,
      permissions: perms as Record<string, string>,
    });
  }

  const custom = await env.DB.prepare(
    'SELECT role_key, name, is_system FROM roles WHERE tenant_id = ? AND is_system = 0 ORDER BY name',
  )
    .bind(tenantId)
    .all<{ role_key: string; name: string; is_system: number }>();

  for (const role of custom.results ?? []) {
    const perms = await env.DB.prepare(
      'SELECT permission, scope FROM role_permissions WHERE tenant_id = ? AND role_key = ?',
    )
      .bind(tenantId, role.role_key)
      .all<{ permission: string; scope: string }>();
    const map: Record<string, string> = {};
    for (const p of perms.results ?? []) map[p.permission] = p.scope;
    roles.push({
      role_key: role.role_key,
      name: role.name,
      is_system: false,
      permissions: map,
    });
  }

  return roles;
}

export async function createRole(
  env: Env,
  tenantId: string,
  input: z.infer<typeof createRoleSchema>,
): Promise<RoleResult> {
  const key = slugify(input.name);
  const exists = await env.DB.prepare(
    'SELECT 1 AS x FROM roles WHERE tenant_id = ? AND role_key = ?',
  )
    .bind(tenantId, key)
    .first();
  if (exists) {
    return { ok: false, code: 'ROLE_EXISTS', message: 'A role with that name already exists.' };
  }

  const now = new Date().toISOString();
  const id = crypto.randomUUID();
  const grants = Object.entries(input.permissions ?? {}).map(([permission, scope]) =>
    env.DB.prepare(
      `INSERT INTO role_permissions (tenant_id, role_key, permission, scope, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
    ).bind(tenantId, key, permission, scope, now, now),
  );

  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO roles (id, tenant_id, role_key, name, is_system, created_at, updated_at)
       VALUES (?, ?, ?, ?, 0, ?, ?)`,
    ).bind(id, tenantId, key, input.name, now, now),
    ...grants,
  ]);

  return {
    ok: true,
    role: {
      role_key: key,
      name: input.name,
      is_system: false,
      permissions: input.permissions ?? {},
    },
  };
}

export async function updateRole(
  env: Env,
  tenantId: string,
  roleKey: string,
  input: z.infer<typeof updateRoleSchema>,
): Promise<RoleResult> {
  const role = await env.DB.prepare(
    'SELECT id, name, is_system FROM roles WHERE tenant_id = ? AND role_key = ?',
  )
    .bind(tenantId, roleKey)
    .first<{ id: string; name: string; is_system: number }>();
  if (!role) {
    return { ok: false, code: 'NOT_FOUND', message: 'That role does not exist.' };
  }
  if (role.is_system) {
    return { ok: false, code: 'SYSTEM_ROLE', message: 'Built-in roles cannot be changed.' };
  }

  const now = new Date().toISOString();
  const statements = [];
  if (input.name != null) {
    statements.push(
      env.DB.prepare('UPDATE roles SET name = ?, updated_at = ? WHERE id = ? AND tenant_id = ?')
        .bind(input.name, now, role.id, tenantId),
    );
  }
  if (input.permissions != null) {
    statements.push(
      env.DB.prepare('DELETE FROM role_permissions WHERE tenant_id = ? AND role_key = ?')
        .bind(tenantId, roleKey),
      ...Object.entries(input.permissions).map(([permission, scope]) =>
        env.DB.prepare(
          `INSERT INTO role_permissions (tenant_id, role_key, permission, scope, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?)`,
        ).bind(tenantId, roleKey, permission, scope, now, now),
      ),
    );
  }
  if (statements.length === 0) {
    return { ok: false, code: 'NOTHING_TO_CHANGE', message: 'Nothing to change.' };
  }
  await env.DB.batch(statements);

  const roles = await listRoles(env, tenantId);
  return { ok: true, role: roles.find((r) => r.role_key === roleKey) };
}

export async function deleteRole(
  env: Env,
  tenantId: string,
  roleKey: string,
): Promise<RoleResult> {
  const role = await env.DB.prepare(
    'SELECT id, is_system FROM roles WHERE tenant_id = ? AND role_key = ?',
  )
    .bind(tenantId, roleKey)
    .first<{ id: string; is_system: number }>();
  if (!role) {
    return { ok: false, code: 'NOT_FOUND', message: 'That role does not exist.' };
  }
  if (role.is_system) {
    return { ok: false, code: 'SYSTEM_ROLE', message: 'Built-in roles cannot be removed.' };
  }

  const inUse = await env.DB.prepare(
    'SELECT 1 AS x FROM users WHERE role_id = ? AND deleted_at IS NULL LIMIT 1',
  )
    .bind(role.id)
    .first();
  if (inUse) {
    return { ok: false, code: 'ROLE_IN_USE', message: 'Someone still has this role. Reassign them first.' };
  }

  const now = new Date().toISOString();
  await env.DB.batch([
    env.DB.prepare('DELETE FROM role_permissions WHERE tenant_id = ? AND role_key = ?').bind(tenantId, roleKey),
    env.DB.prepare('DELETE FROM roles WHERE id = ? AND tenant_id = ?').bind(role.id, tenantId),
  ]);
  return { ok: true };
}
