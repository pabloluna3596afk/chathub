import { getters as accountGetters } from '../accounts';
import { actions, getters, mutations, state } from '../internalTasks';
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
  it('uses the account timezone before the first summary returns', () => {
    const accountState = { records: [] };
    const rootGetters = {
      getCurrentAccountId: 3,
      getCurrentUser: {
        accounts: [{ id: 3, reporting_timezone: 'America/Guayaquil' }],
      },
    };
    rootGetters['accounts/getTimezone'] = accountGetters.getTimezone(
      accountState,
      {},
      {},
      rootGetters
    );
    expect(getters.getTimezone(state, {}, {}, rootGetters)).toBe(
      'America/Guayaquil'
    );
    accountState.records.push({ id: 3, reporting_timezone: 'Europe/Madrid' });
    expect(getters.getTimezone(state, {}, {}, rootGetters)).toBe(
      'Europe/Madrid'
    );
  });
  it('keeps the selected detail when another row is completed', async () => {
    const selected = { id: 42, title: 'Current detail' };
    const localState = {
      ...state,
      selectedTaskRecord: selected,
      conversationRecords: {},
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    InternalTasksAPI.complete.mockResolvedValue({
      data: { id: 9, status: 'completed' },
    });
    await actions.completeTask(
      { commit, dispatch: vi.fn(), state: localState },
      { taskId: 9, conversationId: 1 }
    );
    expect(localState.selectedTaskRecord).toBe(selected);
  });

  it('preserves the authorized source message when a live update omits it', () => {
    const source = { id: 5, content: 'Invoice requested' };
    const localState = {
      ...state,
      selectedTaskRecord: { id: 42, source_message: source },
      conversationRecords: {},
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    actions.handleTaskUpdated(
      { commit, dispatch: vi.fn(), state: localState },
      { internal_task: { id: 42, title: 'Updated title' } }
    );
    expect(localState.selectedTaskRecord).toEqual({
      id: 42,
      title: 'Updated title',
      source_message: source,
    });
  });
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
    InternalTasksAPI.getTasks.mockResolvedValue({
      data: records,
      total: records.length,
      pages: 1,
    });

    await actions.refreshAccountTasks({
      commit,
      dispatch,
      state: { ...state, hasFetchedAccountTasks: true, listQuery: query },
    });

    expect(InternalTasksAPI.getTasks).toHaveBeenCalledWith(query, {
      signal: expect.any(AbortSignal),
    });
    expect(commit).toHaveBeenCalledWith('SET_ACCOUNT_TASKS', {
      data: records,
      total: records.length,
      pages: 1,
    });
    expect(dispatch).toHaveBeenCalledWith('fetchTabCounts');
  });

  it('does not fetch an account list before the user has opened it', async () => {
    const dispatch = vi.fn();

    await actions.refreshAccountTasks({ commit: vi.fn(), dispatch, state });

    expect(InternalTasksAPI.getTasks).not.toHaveBeenCalled();
    expect(dispatch).toHaveBeenCalledWith('fetchTabCounts');
  });
  it('refreshes every loaded page so an edit does not discard later rows', async () => {
    const localState = {
      ...state,
      hasFetchedAccountTasks: true,
      loadedPages: 2,
      accountRecords: [],
      retainedTaskIds: [],
      listQuery: { page: 1 },
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    InternalTasksAPI.getTasks.mockImplementation(({ page }) =>
      Promise.resolve({
        data: [{ id: page }],
        headers: { 'x-total-count': '150' },
      })
    );
    await actions.refreshAccountTasks({
      commit,
      dispatch: vi.fn(),
      state: localState,
    });
    expect(InternalTasksAPI.getTasks).toHaveBeenCalledTimes(2);
    expect(localState.accountRecords.map(task => task.id)).toEqual([1, 2]);
    expect(localState.loadedPages).toBe(2);
    expect(localState.total).toBe(150);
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
      { commit: vi.fn(), dispatch, state },
      { taskId: 9, conversationId: 1, payload: {} }
    );

    expect(dispatch).toHaveBeenCalledWith('refreshAccountTasks');
  });
  it('keeps a retained completion current when it is reopened by a live event', () => {
    const localState = {
      ...state,
      accountRecords: [{ id: 9, title: 'Call', status: 'completed' }],
      retainedTaskIds: [9],
      conversationRecords: {},
    };
    mutations.SET_ACCOUNT_TASKS(localState, { data: [], total: 0 });
    mutations.UPDATE_TASK(localState, { data: { id: 9, status: 'pending' } });
    expect(localState.accountRecords[0].status).toBe('pending');
    mutations.SET_ACCOUNT_TASKS(localState, {
      data: [{ id: 9, title: 'Call', status: 'pending' }],
      total: 1,
    });
    expect(localState.accountRecords).toHaveLength(1);
    expect(localState.accountRecords[0].status).toBe('pending');
    mutations.RELEASE_TASK(localState, 9);
    expect(localState.retainedTaskIds).toEqual([]);
  });
  it('retains the canonical row before a completion event can arrive, and releases it on reopening', async () => {
    vi.useFakeTimers();
    const localState = {
      ...state,
      isListMounted: true,
      retainedTaskIds: [],
      accountRecords: [{ id: 9, status: 'pending' }],
      conversationRecords: {},
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    let resolveCompletion;
    InternalTasksAPI.complete.mockImplementation(
      () =>
        new Promise(resolve => {
          resolveCompletion = resolve;
        })
    );
    try {
      const completion = actions.completeTask(
        { commit, dispatch: vi.fn(), state: localState },
        { taskId: 9 }
      );
      expect(localState.retainedTaskIds).toEqual([9]);
      mutations.UPDATE_TASK(localState, {
        data: { id: 9, status: 'completed' },
      });
      mutations.SET_ACCOUNT_TASKS(localState, { data: [], total: 0 });
      expect(localState.accountRecords[0].status).toBe('completed');
      resolveCompletion({ data: { id: 9, status: 'completed' } });
      await completion;
      mutations.UPDATE_TASK(localState, { data: { id: 9, status: 'pending' } });
      expect(localState.accountRecords[0].status).toBe('pending');
      expect(localState.retainedTaskIds).toEqual([]);
      expect(vi.getTimerCount()).toBe(0);
    } finally {
      mutations.CLEAR_RETAINED_TASKS(localState);
      vi.useRealTimers();
    }
  });
  it.each(['completeTask', 'updateTask'])(
    'ends the completion hold after eight seconds and clears it when leaving the list via %s',
    async action => {
      vi.useFakeTimers();
      const localState = {
        ...state,
        isListMounted: true,
        retainedTaskIds: [],
        accountRecords: [{ id: 9, status: 'pending' }],
        conversationRecords: {},
      };
      const commit = (type, payload) => mutations[type](localState, payload);
      const dispatch = vi.fn();
      InternalTasksAPI[
        action === 'completeTask' ? 'complete' : 'update'
      ].mockResolvedValue({
        data: { id: 9, status: 'completed' },
      });
      try {
        await actions[action](
          { commit, dispatch, state: localState },
          {
            taskId: 9,
            ...(action === 'updateTask'
              ? {
                  payload: { status: 'completed' },
                  optimisticData: { status: 'completed' },
                }
              : {}),
          }
        );
        await vi.advanceTimersByTimeAsync(7999);
        expect(localState.retainedTaskIds).toEqual([9]);
        await vi.advanceTimersByTimeAsync(1);
        expect(localState.retainedTaskIds).toEqual([]);
        expect(dispatch).toHaveBeenCalledTimes(2);
        await actions[action](
          { commit, dispatch, state: localState },
          {
            taskId: 9,
            ...(action === 'updateTask'
              ? {
                  payload: { status: 'completed' },
                  optimisticData: { status: 'completed' },
                }
              : {}),
          }
        );
        mutations.SET_LIST_MOUNTED(localState, false);
        expect(localState.retainedTaskIds).toEqual([]);
        expect(vi.getTimerCount()).toBe(0);
      } finally {
        mutations.CLEAR_RETAINED_TASKS(localState);
        vi.useRealTimers();
      }
    }
  );
  it('preserves the completion hold if an optimistic reopen is rejected', async () => {
    vi.useFakeTimers();
    const localState = {
      ...state,
      isListMounted: true,
      retainedTaskIds: [],
      accountRecords: [{ id: 9, status: 'pending' }],
      conversationRecords: {},
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    const dispatch = vi.fn();
    InternalTasksAPI.complete.mockResolvedValue({
      data: { id: 9, status: 'completed' },
    });
    InternalTasksAPI.update.mockRejectedValue(new Error('Rejected'));
    try {
      await actions.completeTask(
        { commit, dispatch, state: localState },
        { taskId: 9 }
      );
      await expect(
        actions.updateTask(
          { commit, dispatch, state: localState },
          {
            taskId: 9,
            payload: { status: 'pending' },
            optimisticData: { id: 9, status: 'pending' },
          }
        )
      ).rejects.toThrow('Rejected');
      expect(localState.accountRecords[0].status).toBe('completed');
      expect(localState.retainedTaskIds).toEqual([9]);
      expect(vi.getTimerCount()).toBe(1);
    } finally {
      mutations.CLEAR_RETAINED_TASKS(localState);
      vi.useRealTimers();
    }
  });
  it('rolls an optimistic cell edit back if the server refuses it', async () => {
    const original = { id: 9, priority: 'normal', status: 'pending' };
    const localState = {
      ...state,
      accountRecords: [original],
      conversationRecords: {},
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    let rejectUpdate;
    InternalTasksAPI.update.mockImplementation(
      () =>
        new Promise((resolve, reject) => {
          rejectUpdate = reject;
        })
    );
    const result = actions.updateTask(
      { commit, dispatch: vi.fn(), state: localState },
      {
        taskId: 9,
        payload: { priority: 'urgent' },
        optimisticData: { ...original, priority: 'urgent' },
      }
    );
    expect(localState.accountRecords[0].priority).toBe('urgent');
    rejectUpdate(new Error('Unavailable'));
    await expect(result).rejects.toThrow('Unavailable');
    expect(localState.accountRecords[0].priority).toBe('normal');
  });
  it.each([
    [{ status: 'waiting_external' }, 'normal', 'waiting_external'],
    [{ priority: 'high' }, 'high', 'pending'],
    [{ priority: 'urgent' }, 'urgent', 'pending'],
  ])(
    'preserves a received remote change %j after a rejected edit',
    async (remote, priority, status) => {
      const original = {
        id: 9,
        priority: 'normal',
        status: 'pending',
        conversation: { id: 1 },
      };
      const localState = {
        ...state,
        accountRecords: [original],
        selectedTaskRecord: original,
        conversationRecords: { 1: [original] },
      };
      const commit = (type, payload) => mutations[type](localState, payload);
      let rejectUpdate;
      InternalTasksAPI.update.mockImplementation(
        () =>
          new Promise((resolve, reject) => {
            rejectUpdate = reject;
          })
      );
      const result = actions.updateTask(
        { commit, dispatch: vi.fn(), state: localState },
        {
          taskId: 9,
          conversationId: 1,
          payload: { priority: 'urgent' },
          optimisticData: { ...original, priority: 'urgent' },
        }
      );
      const received = { ...original, ...remote };
      actions.handleTaskUpdated(
        { commit, dispatch: vi.fn(), state: localState },
        { internal_task: received }
      );
      mutations.SET_ACCOUNT_TASKS(localState, { data: [received] });
      rejectUpdate(new Error('Rejected'));
      await expect(result).rejects.toThrow('Rejected');
      [
        localState.accountRecords[0],
        localState.selectedTaskRecord,
        localState.conversationRecords[1][0],
      ].forEach(task => {
        expect(task.priority).toBe(priority);
        expect(task.status).toBe(status);
      });
    }
  );
  it.each([
    [{ status: 'waiting_external' }, 'normal', 'waiting_external'],
    [{ priority: 'urgent' }, 'urgent', 'pending'],
  ])(
    'keeps ownership of untouched fields after a partial live update %j',
    async (remote, priority, status) => {
      const original = { id: 9, priority: 'normal', status: 'pending' };
      const localState = {
        ...state,
        accountRecords: [original],
        selectedTaskRecord: original,
        conversationRecords: {},
      };
      const commit = (type, payload) => mutations[type](localState, payload);
      let rejectUpdate;
      InternalTasksAPI.update.mockImplementation(
        () =>
          new Promise((resolve, reject) => {
            rejectUpdate = reject;
          })
      );
      const result = actions.updateTask(
        { commit, dispatch: vi.fn(), state: localState },
        {
          taskId: 9,
          payload: { priority: 'urgent' },
          optimisticData: { ...original, priority: 'urgent' },
        }
      );
      actions.handleTaskUpdated(
        { commit, dispatch: vi.fn(), state: localState },
        { internal_task: { id: 9, ...remote } }
      );
      rejectUpdate(new Error('Rejected'));
      await expect(result).rejects.toThrow('Rejected');
      [localState.accountRecords[0], localState.selectedTaskRecord].forEach(
        task => {
          expect(task.priority).toBe(priority);
          expect(task.status).toBe(status);
        }
      );
    }
  );
  it('does not restore a task removed while the edit was pending', async () => {
    const original = {
      id: 9,
      priority: 'normal',
      status: 'pending',
      conversation: { id: 1 },
    };
    const localState = {
      ...state,
      accountRecords: [original],
      selectedTaskRecord: original,
      conversationRecords: { 1: [original] },
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    let rejectUpdate;
    InternalTasksAPI.update.mockImplementation(
      () =>
        new Promise((resolve, reject) => {
          rejectUpdate = reject;
        })
    );
    const result = actions.updateTask(
      { commit, dispatch: vi.fn(), state: localState },
      {
        taskId: 9,
        payload: { priority: 'urgent' },
        optimisticData: { ...original, priority: 'urgent' },
      }
    );
    mutations.REMOVE_INTERNAL_TASK(localState, 9);
    rejectUpdate(new Error('Rejected'));
    await expect(result).rejects.toThrow('Rejected');
    expect(localState.accountRecords).toEqual([]);
    expect(localState.selectedTaskRecord).toBeNull();
    expect(localState.conversationRecords[1]).toEqual([]);
  });
  it('uses the refreshed field in an open detail when only the list receives the refresh', async () => {
    const original = { id: 9, priority: 'normal', status: 'pending' };
    const localState = {
      ...state,
      accountRecords: [original],
      selectedTaskRecord: original,
      conversationRecords: {},
    };
    const commit = (type, payload) => mutations[type](localState, payload);
    let rejectUpdate;
    InternalTasksAPI.update.mockImplementation(
      () =>
        new Promise((resolve, reject) => {
          rejectUpdate = reject;
        })
    );
    const result = actions.updateTask(
      { commit, dispatch: vi.fn(), state: localState },
      {
        taskId: 9,
        payload: { priority: 'urgent' },
        optimisticData: { ...original, priority: 'urgent' },
      }
    );
    mutations.SET_ACCOUNT_TASKS(localState, {
      data: [{ ...original, priority: 'high' }],
    });
    rejectUpdate(new Error('Rejected'));
    await expect(result).rejects.toThrow('Rejected');
    expect(localState.accountRecords[0].priority).toBe('high');
    expect(localState.selectedTaskRecord.priority).toBe('high');
  });
});
