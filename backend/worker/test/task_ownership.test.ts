/**
 * Task ownership: once a task is claimed, only the person who claimed it (or a
 * manager) may move it. Role says *what* you may do; the assignment says *which*
 * task is yours. This pins the rule directly on `prepareTaskPatch` so the API
 * path cannot drift from it.
 */
import { describe, expect, it } from 'vitest';
import { prepareTaskPatch } from '../src/tasks';
import type { AuthContext } from '../src/types';

const user = (id: string, role = 'designer'): AuthContext => ({
  userId: id,
  tenantId: 't',
  branchId: null,
  role,
  permissions: { 'task.update': 'own' },
  permissionVersion: 1,
  deviceId: 'd',
});

const ASSIGNEE = 'user-a';
const OTHER = 'user-b';

describe('task ownership', () => {
  it('lets the assignee advance their own task', () => {
    const result = prepareTaskPatch(
      { status: 'done' },
      { status: 'in_progress', assigned_to: ASSIGNEE },
      user(ASSIGNEE),
    );
    expect('error' in result).toBe(false);
  });

  it('refuses a different worker from moving a claimed task', () => {
    const result = prepareTaskPatch(
      { status: 'done' },
      { status: 'in_progress', assigned_to: ASSIGNEE },
      user(OTHER),
    );
    expect('error' in result).toBe(true);
    expect((result as { error: { code: string } }).error.code).toBe(
      'NOT_YOUR_TASK',
    );
  });

  it('lets a manager move anyone else’s task', () => {
    const result = prepareTaskPatch(
      { status: 'done' },
      { status: 'in_progress', assigned_to: ASSIGNEE },
      user('manager', 'owner'),
    );
    expect('error' in result).toBe(false);
  });

  it('still lets anyone claim an unowned task', () => {
    const result = prepareTaskPatch(
      { status: 'assigned' },
      { status: 'available', assigned_to: null },
      user(OTHER),
    );
    expect('error' in result).toBe(false);
  });
});
