/**
 * Production workflow stages: the ordered steps every job splits into.
 *
 * The owner edits the whole list at once (add/remove/reorder/rename + a role
 * per stage). The result is what task generation reads off /v1/catalogue, so a
 * device picks the new workflow up on its next sync. Existing orders keep the
 * tasks they already have — only new orders use the edited list.
 */
import { z } from 'zod';
import { DEFAULT_WORKFLOW } from './catalogue';
import { systemRoleBase } from './policy';
import type { AuthContext, Env } from './types';

export interface StageRow {
  id: string;
  stage_key: string;
  name: string;
  sequence: number;
  required_role: string;
}

/** The tenant's current stages, or the default flow until the owner edits it. */
export async function listStages(env: Env, tenantId: string): Promise<StageRow[]> {
  const result = await env.DB.prepare(
    `SELECT id, stage_key, name_en AS name, sequence, required_role
       FROM workflow_stages
      WHERE tenant_id = ? AND deleted_at IS NULL
      ORDER BY sequence`,
  )
    .bind(tenantId)
    .all<StageRow>();
  if ((result.results ?? []).length > 0) return result.results ?? [];
  return DEFAULT_WORKFLOW.map((s) => ({
    id: `default_${s.stage_key}`,
    stage_key: s.stage_key,
    name: s.name_en,
    sequence: s.sequence,
    required_role: s.required_role,
  }));
}

export const setStagesSchema = z.object({
  stages: z
    .array(
      z.object({
        name: z.string().trim().min(2).max(40),
        role: z.string().trim().min(2).max(40),
      }),
    )
    .min(1),
});

function slugify(name: string): string {
  return name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'stage';
}

export interface SetStagesResult {
  ok: boolean;
  code?: string;
  message?: string;
  stages?: StageRow[];
}

export async function setStages(
  env: Env,
  ctx: AuthContext,
  input: z.infer<typeof setStagesSchema>,
): Promise<SetStagesResult> {
  // Every stage's role must already exist — system or a custom role the owner
  // created — or a job would spawn tasks nobody can claim.
  for (const stage of input.stages) {
    if (systemRoleBase(stage.role)) continue;
    const role = await env.DB.prepare(
      'SELECT 1 AS x FROM roles WHERE tenant_id = ? AND role_key = ? AND is_system = 0',
    )
      .bind(ctx.tenantId, stage.role)
      .first();
    if (!role) {
      return {
        ok: false,
        code: 'UNKNOWN_ROLE',
        message: `No role named "${stage.role}". Create it in Settings → Roles first.`,
      };
    }
  }

  const now = new Date().toISOString();
  const rows = input.stages.map((stage, index) => ({
    id: crypto.randomUUID(),
    stage_key: slugify(stage.name),
    name: stage.name,
    role: stage.role,
    sequence: (index + 1) * 10,
  }));

  await env.DB.batch([
    // Hard-delete the old set (reference data; tasks keep their own stage_key
    // string, so removing a stage never rewrites a task already on the board).
    env.DB.prepare('DELETE FROM workflow_stages WHERE tenant_id = ?').bind(ctx.tenantId),
    ...rows.map((r) =>
      env.DB.prepare(
        `INSERT INTO workflow_stages (id, tenant_id, workflow_key, stage_key, name_en, name_ar,
          sequence, required_role, waits_for_previous, created_at, updated_at, version, deleted_at)
         VALUES (?, ?, 'print_std', ?, ?, NULL, ?, ?, 1, ?, ?, 1, NULL)`,
      ).bind(r.id, ctx.tenantId, r.stage_key, r.name, r.sequence, r.role, now, now),
    ),
    // workflow_stages is not in the catalogue high-water mark, so stamp the
    // marker to move catalogue_version and make every device re-pull.
    env.DB.prepare(
      `INSERT INTO settings (tenant_id, key, value_json, updated_at, updated_by, version)
       VALUES (?, 'catalogue_version', ?, ?, ?, 1)
       ON CONFLICT(tenant_id, key) DO UPDATE SET
         value_json = excluded.value_json,
         updated_at = excluded.updated_at,
         updated_by = excluded.updated_by,
         version = settings.version + 1`,
    ).bind(ctx.tenantId, JSON.stringify({ at: now }), now, ctx.userId),
  ]);

  return { ok: true, stages: await listStages(env, ctx.tenantId) };
}
