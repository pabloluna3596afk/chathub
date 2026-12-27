import { actions, mutations, state } from '../internalTasks';
import InternalTasksAPI from '../../../api/internalTasks';

vi.mock('../../../api/internalTasks', () => ({
  default: {
    getTasks: vi.fn(),
    update: vi.fn(),
    start: vi.fn(),
    complete: vi.fn(),
  },
}));

describe('internal task list consistency', () => {
  it('keeps pool events out of the account list until the filtered query returns', () => {
    const localState = {
      ...state,
      accountRecords: [],
      listQuery: { assigned_to: 'me' },
    };

    mutations.UPDATE_TASK(localState, {
      data: { id: 9, status: 'pending', assigned_to_id: null },
    });

    expect(localState.accountRecords).toEqual([]);
  });

  it('does not remove completed tasks from a completed list on an update', () => {
    const task = { id: 9, status: 'completed' };
    const localState = {
      ...state,
      accountRecords: [task],
      listQuery: { status: 'completed,cancelled' },
    };

    mutations.UPDATE_TASK(localState, { data: task });

    expect(localState.accountRecords).toEqual([task]);
  });

  it('refreshes an already loaded empty list with the active filters', async () => {
    const commit = vi.fn();
    const dispatch = vi.fn();
    const query = { assigned_to: 'me', team_id: 7, overdue: true };
    const records = [{ id: 9, status: 'pending' }];
    InternalTasksAPI.getTasks.mockResolvedValue({ data: records });

    await actions.refreshAccountTasks({
      commit,
      dispatch,
      state: { ...state, hasFetchedAccountTasks: true, listQuery: query },
    });

    expect(InternalTasksAPI.getTasks).toHaveBeenCalledWith(query);
    expect(commit).toHaveBeenCalledWith('SET_ACCOUNT_TASKS', { data: records });
    expect(dispatch).toHaveBeenCalledWith('fetchTabCounts', { teamId: 7 });
  });

  it('does not fetch an account list before the user has opened it', async () => {
    const dispatch = vi.fn();

    await actions.refreshAccountTasks({ commit: vi.fn(), dispatch, state });

    expect(InternalTasksAPI.getTasks).not.toHaveBeenCalled();
    expect(dispatch).toHaveBeenCalledWith('fetchTabCounts');
  });

  it('refreshes the active query and counts after an update event', () => {
    const dispatch = vi.fn();

    actions.handleTaskUpdated(
      { commit: vi.fn(), dispatch, state },
      { internal_task: { id: 9, status: 'pending' } }
    );

    expect(dispatch).toHaveBeenCalledWith('refreshAccountTasks');
  });

  it.each([
    ['updateTask', 'update'],
    ['startTask', 'start'],
    ['completeTask', 'complete'],
  ])('refreshes the active query after %s', async (action, method) => {
    const dispatch = vi.fn();
    InternalTasksAPI[method].mockResolvedValue({
      data: { id: 9, status: 'in_progress' },
    });

    await actions[action](
      { commit: vi.fn(), dispatch },
      { taskId: 9, conversationId: 1, payload: {} }
    );

    expect(dispatch).toHaveBeenCalledWith('refreshAccountTasks');
  });
});
