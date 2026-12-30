import { useInternalTaskPermissions } from '../useInternalTaskPermissions';

const data = vi.hoisted(() => ({
  getCurrentUser: { id: 9, accounts: [{ id: 1, role: 'agent' }] },
  'teams/getMyTeams': [{ id: 3 }],
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => ({
    get value() {
      return data[key];
    },
  }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: { value: 1 } }),
}));

describe('task cell permissions', () => {
  it.each([
    [{ createdBy: { id: 9 } }, true],
    [{ assignedToId: 9 }, true],
    [{ teamId: 3 }, true],
    [{ assignedToId: 10, teamId: 3 }, false],
    [{ createdBy: { id: 10 } }, false],
    [{ teamId: 4 }, false],
  ])(
    'shows editable cells for the same owners as the task policy: %o',
    (task, allowed) => {
      expect(useInternalTaskPermissions().canEdit(task)).toBe(allowed);
    }
  );
  it('preserves claim-and-complete for an unassigned open task', () => {
    const { canEdit, canComplete } = useInternalTaskPermissions();
    const task = { status: 'pending', createdBy: { id: 10 } };
    expect(canEdit(task)).toBe(false);
    expect(canComplete(task)).toBe(true);
    expect(canComplete({ ...task, status: 'completed' })).toBe(false);
  });
});
