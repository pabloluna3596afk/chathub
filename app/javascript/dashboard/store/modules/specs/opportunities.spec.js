import { beforeEach, describe, expect, it, vi } from 'vitest';
import {
  actions,
  getters,
  mutations,
  state as initialState,
} from '../opportunities';
import SalesPipelineAPI from '../../../api/salesPipeline';
import OpportunitiesAPI from '../../../api/opportunities';

vi.mock('../../../api/salesPipeline', () => ({
  default: { get: vi.fn(), activate: vi.fn(), update: vi.fn() },
}));
vi.mock('../../../api/pipelineStages', () => ({
  default: {
    get: vi.fn(),
    list: vi.fn(),
    create: vi.fn(),
    update: vi.fn(),
    remove: vi.fn(),
    reorder: vi.fn(),
  },
}));
vi.mock('../../../api/opportunityLostReasons', () => ({
  default: { list: vi.fn(), create: vi.fn(), update: vi.fn(), delete: vi.fn() },
}));
vi.mock('../../../api/opportunities', () => ({
  default: {
    getTasks: vi.fn(),
    board: vi.fn(),
    show: vi.fn(),
    create: vi.fn(),
    update: vi.fn(),
    move: vi.fn(),
    win: vi.fn(),
    lose: vi.fn(),
    reopen: vi.fn(),
    delete: vi.fn(),
    getByContact: vi.fn(),
  },
}));

const freshState = () => JSON.parse(JSON.stringify(initialState));

describe('opportunities Vuex module', () => {
  it.each(['create', 'update', 'transition', 'remove'])(
    'allows only one pending %s request and unlocks after a failure',
    async action => {
      const moduleState = freshState();
      moduleState.accountId = 6;
      const method = { transition: 'win', remove: 'delete' }[action] || action;
      let reject;
      OpportunitiesAPI[method].mockReturnValue(
        new Promise((_, fail) => {
          reject = fail;
        })
      );
      const context = {
        state: moduleState,
        commit: (type, payload) => mutations[type](moduleState, payload),
        dispatch: vi.fn(() => Promise.resolve()),
      };
      const payload = { accountId: 6, id: 2, action: 'win', payload: {} };
      const first = actions[action](context, payload).catch(error => error);
      const second = actions[action](context, payload).catch(error => error);
      try {
        expect(OpportunitiesAPI[method]).toHaveBeenCalledTimes(1);
        expect(moduleState.uiFlags.isMutating).toBe(true);
      } finally {
        reject(new Error('local failure'));
        await Promise.all([first, second]);
      }
      expect(moduleState.uiFlags.isMutating).toBe(false);
    }
  );

  it.each([
    [
      'amount',
      { amount: 99 },
      { amount: '99' },
      { assignee: { id: 8, name: 'Remote' } },
    ],
    [
      'owner',
      { assignee_id: 9 },
      { assignee: { id: 9, name: 'Local' } },
      { amount: '88' },
    ],
    [
      'stage',
      { pipeline_stage_id: 2 },
      true,
      { amount: '88', assignee: { id: 8, name: 'Remote' } },
    ],
  ])(
    'rolls back only the failed %s edit after another person updates the sale',
    async (field, payload, optimistic, remote) => {
      const moduleState = freshState();
      moduleState.accountId = 6;
      const original = {
        id: 1,
        amount: '10',
        assignee: { id: 7 },
        stage: { id: 1, kind: 'open' },
        status: 'open',
        stageEnteredAt: 1,
        movementAt: 1,
      };
      moduleState.byId = { 1: original };
      moduleState.list = [1];
      moduleState.conversationRecord = original;
      moduleState.stages = [original.stage, { id: 2, kind: 'open' }];
      moduleState.board = [
        { id: 1, count: 1, amountTotal: '10', opportunities: [original] },
        { id: 2, count: 0, amountTotal: '0', opportunities: [] },
      ];
      let rejectSave;
      const method = field === 'stage' ? 'move' : 'update';
      OpportunitiesAPI[method].mockReturnValue(
        new Promise((_, reject) => {
          rejectSave = reject;
        })
      );
      const context = {
        state: moduleState,
        commit: (type, record) => mutations[type](moduleState, record),
        dispatch: vi.fn(() => Promise.resolve()),
      };
      const pending = actions[field === 'stage' ? 'transition' : 'update'](
        context,
        {
          accountId: 6,
          id: 1,
          action: 'move',
          payload,
          optimistic,
        }
      ).catch(error => error);
      mutations.SET_OPPORTUNITIES_RECORD(moduleState, {
        ...moduleState.byId[1],
        ...remote,
      });
      rejectSave(new Error('save failed'));
      await pending;
      expect(moduleState.byId[1]).toMatchObject({ ...original, ...remote });
      expect(moduleState.conversationRecord).toMatchObject({
        ...original,
        ...remote,
      });
      expect(moduleState.board[0].opportunities[0]).toMatchObject({
        ...original,
        ...remote,
      });
      expect(moduleState.board[1].opportunities).toEqual([]);
    }
  );

  it('does not replace a recovered list error with an older rejected request', async () => {
    const moduleState = freshState();
    moduleState.accountId = 6;
    const context = {
      state: moduleState,
      commit: (type, payload) => mutations[type](moduleState, payload),
    };
    let rejectOld;
    OpportunitiesAPI.getTasks.mockReturnValueOnce(
      new Promise((_, reject) => {
        rejectOld = reject;
      })
    );
    const old = actions
      .fetchList(context, { accountId: 6 })
      .catch(error => error);
    OpportunitiesAPI.getTasks.mockResolvedValueOnce({
      data: { payload: [], meta: { count: 0, current_page: 1 } },
    });
    await actions.fetchList(context, { accountId: 6 });
    rejectOld(new Error('outdated failure'));
    await old;
    expect(moduleState.uiFlags.error).toBeNull();
  });
  beforeEach(() => {
    vi.clearAllMocks();
    actions.cancelRequests();
  });

  it.each(['recent_movement', 'oldest_movement', 'amount_desc', 'amount_asc'])(
    'repositions a realtime or amount edit using %s',
    sort => {
      const moduleState = freshState();
      const first = { id: 1, stage: { id: 1 }, amount: '10', movementAt: 10 };
      const second = { id: 2, stage: { id: 1 }, amount: '20', movementAt: 20 };
      moduleState.boardQuery = { sort };
      moduleState.listQuery = { sort };
      moduleState.byId = { 1: first, 2: second };
      moduleState.list = [1, 2];
      moduleState.board = [{ id: 1, opportunities: [first, second] }];
      mutations.SET_OPPORTUNITIES_RECORD(moduleState, {
        ...first,
        amount: '30',
        movementAt: 30,
      });
      const expected = ['recent_movement', 'amount_desc'].includes(sort)
        ? [1, 2]
        : [2, 1];
      expect(moduleState.board[0].opportunities.map(row => row.id)).toEqual(
        expected
      );
      expect(moduleState.list).toEqual(expected);
    }
  );

  it('loads backend pipeline and uses API stage IDs and kinds', async () => {
    const moduleState = freshState();
    const commit = (type, payload) => mutations[type](moduleState, payload);
    SalesPipelineAPI.get.mockResolvedValue({
      data: {
        activated: true,
        stages: [{ id: 31, name: 'New', kind: 'open', system_key: 'new' }],
        lost_reasons: [{ id: 81, name: 'Price', archived: false }],
        settings: { reentry_days: 7 },
      },
    });
    await actions.setAccount({ commit, state: moduleState }, 9);
    await actions.fetchPipeline(
      { state: moduleState, commit },
      { accountId: 9 }
    );
    expect(moduleState.stages[0]).toMatchObject({ id: 31, systemKey: 'new' });
    expect(moduleState.lostReasons[0]).toMatchObject({
      id: 81,
      archived: false,
    });
    expect(moduleState.settings.reentryDays).toBe(7);
  });

  it('does not apply a response after switching accounts', async () => {
    const moduleState = freshState();
    moduleState.accountId = 2;
    SalesPipelineAPI.get.mockResolvedValue({
      data: {
        activated: true,
        stages: [{ id: 1 }],
        lost_reasons: [],
        settings: {},
      },
    });
    await actions.fetchPipeline(
      { state: moduleState, commit: vi.fn() },
      { accountId: 1 }
    );
    expect(moduleState.activated).toBe(false);
  });

  it('loads paginated list results from the server without inventing a status filter', async () => {
    const moduleState = freshState();
    moduleState.accountId = 6;
    const commit = (type, payload) => mutations[type](moduleState, payload);
    const payload = [
      {
        id: 73,
        status: 'won',
        stage: { id: 90, name: 'Won', kind: 'won' },
        contact: { id: 41, name: 'Real contact' },
        amount: '125.50',
      },
    ];
    OpportunitiesAPI.getTasks.mockResolvedValue({
      data: { payload, meta: { count: 26, current_page: 1 } },
    });
    await actions.fetchList(
      { state: moduleState, commit },
      { accountId: 6, params: { page: 1 } }
    );
    expect(OpportunitiesAPI.getTasks).toHaveBeenCalledWith(
      { page: 1 },
      expect.objectContaining({ signal: expect.any(AbortSignal) })
    );
    expect(moduleState.byId[73]).toMatchObject({
      status: 'won',
      stage: { id: 90, kind: 'won' },
      amount: '125.50',
    });
    expect(moduleState.meta).toEqual({ count: 26, currentPage: 1 });
  });

  it('upserts details and Cable records without adding them to filtered list IDs', () => {
    const moduleState = freshState();
    moduleState.list = [1];
    moduleState.listQuery = { stage_id: 31, assignee_id: 8 };
    mutations.SET_OPPORTUNITIES_RECORD(moduleState, {
      id: 2,
      stage: { id: 40 },
      assignee: { id: 9 },
    });
    expect(moduleState.byId[2]).toBeTruthy();
    expect(moduleState.list).toEqual([1]);
  });

  it('drops stale mutation results after account A to B to A', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    moduleState.byId[15] = { id: 15, amount: '10' };
    let resolveUpdate;
    OpportunitiesAPI.update.mockReturnValue(
      new Promise(resolve => {
        resolveUpdate = resolve;
      })
    );
    const context = {
      state: moduleState,
      commit: (type, payload) => mutations[type]?.(moduleState, payload),
      dispatch: vi.fn(() => Promise.resolve()),
    };
    const pending = actions.update(context, {
      accountId: 4,
      id: 15,
      payload: { amount: 20 },
    });
    actions.setAccount(context, 5);
    actions.setAccount(context, 4);
    moduleState.byId[15] = { id: 15, amount: '30' };
    resolveUpdate({ data: { id: 15, amount: '20' } });
    await expect(pending).resolves.toBeNull();
    expect(moduleState.byId[15].amount).toBe('30');
    expect(moduleState.uiFlags.isMutating).toBe(false);
  });

  it('does not surface a stale mutation error after account A to B to A', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    let rejectUpdate;
    OpportunitiesAPI.update.mockReturnValue(
      new Promise((_, reject) => {
        rejectUpdate = reject;
      })
    );
    const context = {
      state: moduleState,
      commit: (type, payload) => mutations[type]?.(moduleState, payload),
      dispatch: vi.fn(() => Promise.resolve()),
    };
    const pending = actions.update(context, {
      accountId: 4,
      id: 15,
      payload: { amount: 20 },
    });
    actions.setAccount(context, 5);
    actions.setAccount(context, 4);
    rejectUpdate(new Error('old request rejected'));
    await expect(pending).resolves.toBeNull();
    expect(moduleState.uiFlags.error).toBeNull();
    expect(moduleState.uiFlags.isMutating).toBe(false);
  });

  it('uses the flat opportunity response and refetches the contact after delete', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    moduleState.currentContactId = 12;
    moduleState.conversationRecord = { id: 15, contact: { id: 12 } };
    OpportunitiesAPI.delete.mockResolvedValue({ data: {} });
    const dispatch = vi.fn(() => Promise.resolve());
    await actions.remove(
      {
        state: moduleState,
        commit: (type, payload) => mutations[type]?.(moduleState, payload),
        dispatch,
      },
      { accountId: 4, id: 15 }
    );
    expect(dispatch).toHaveBeenCalledWith('fetchContactOpportunity', {
      accountId: 4,
      contactId: 12,
    });
    expect(moduleState.conversationRecord).toBeNull();
  });

  it('syncs a remote contact opportunity through create, close, and reopen while the panel is empty', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    moduleState.currentContactId = 12;
    const commit = (type, payload) => mutations[type]?.(moduleState, payload);
    const rootState = { route: { name: 'conversations_dashboard_index' } };
    const context = { state: moduleState, commit, rootState };
    context.dispatch = (type, payload) => {
      const action = actions[type];
      return action ? action(context, payload) : Promise.resolve();
    };

    const created = {
      id: 15,
      status: 'open',
      contact: { id: 12, name: 'Contact C' },
      stage: { id: 21, name: 'New', kind: 'open' },
    };
    const reopened = {
      ...created,
      stage: { id: 22, name: 'Interested', kind: 'open' },
      stage_changes: [{ id: 4, reason: 'reopened' }],
    };
    OpportunitiesAPI.getByContact
      .mockResolvedValueOnce({ data: { payload: [created] } })
      .mockResolvedValueOnce({ data: { payload: [] } })
      .mockResolvedValueOnce({ data: { payload: [], meta: { count: 0 } } })
      .mockResolvedValueOnce({ data: { payload: [reopened] } });
    OpportunitiesAPI.show
      .mockResolvedValueOnce({ data: created })
      .mockResolvedValueOnce({ data: reopened });

    await actions.handleCreated(context, {
      account_id: 4,
      opportunity: created,
    });
    expect(moduleState.conversationRecord).toMatchObject({
      id: 15,
      contact: { id: 12 },
      stage: { id: 21 },
    });

    await actions.handleUpdated(context, {
      account_id: 4,
      opportunity: { ...created, status: 'won' },
    });
    expect(moduleState.conversationRecord).toBeNull();

    await actions.handleCreated(context, {
      account_id: 4,
      opportunity: {
        id: 16,
        status: 'open',
        contact: { id: 13, name: 'Contact D' },
      },
    });
    expect(OpportunitiesAPI.getByContact).toHaveBeenCalledTimes(3);
    expect(moduleState.conversationRecord).toBeNull();

    await actions.handleUpdated(context, {
      account_id: 4,
      opportunity: reopened,
    });
    expect(moduleState.conversationRecord).toMatchObject({
      id: 15,
      stage: { id: 22, name: 'Interested' },
      stageChanges: [{ id: 4, reason: 'reopened' }],
    });
    expect(OpportunitiesAPI.getByContact).toHaveBeenNthCalledWith(
      4,
      12,
      { status: 'open' },
      expect.objectContaining({ signal: expect.any(AbortSignal) })
    );
  });

  it('reloads selected history after Cable update and rejects foreign account events', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    moduleState.selected = { id: 15, stageChanges: [{ id: 1 }] };
    const commit = (type, payload) => mutations[type]?.(moduleState, payload);
    const dispatch = vi.fn((type, payload) => {
      const action = actions[type];
      return action
        ? action(
            { state: moduleState, commit, dispatch, rootState: {} },
            payload
          )
        : Promise.resolve();
    });
    await actions.handleUpdated(
      { state: moduleState, commit, dispatch },
      {
        account_id: 5,
        opportunity: { id: 15, status: 'open' },
      }
    );
    expect(dispatch).not.toHaveBeenCalled();
    OpportunitiesAPI.show.mockResolvedValue({
      data: { id: 15, status: 'open', stage_changes: [{ id: 1 }] },
    });
    await actions.handleUpdated(
      { state: moduleState, commit, dispatch },
      {
        account_id: 4,
        opportunity: { id: 15, status: 'open' },
      }
    );
    expect(moduleState.selected.stageChanges).toEqual([{ id: 1 }]);
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 15,
        status: 'open',
        stage_changes: [{ id: 2, actor: { name: 'Backend user' } }],
      },
    });
    await actions.handleUpdated(
      { state: moduleState, commit, dispatch },
      {
        account_id: 4,
        opportunity: { id: 15, status: 'won' },
      }
    );
    expect(moduleState.selected.stageChanges).toEqual([
      { id: 2, actor: { name: 'Backend user' } },
    ]);
    OpportunitiesAPI.show.mockRejectedValue({ response: { status: 404 } });
    await expect(
      actions.handleUpdated(
        { state: moduleState, commit, dispatch },
        {
          account_id: 4,
          opportunity: { id: 15, status: 'lost' },
        }
      )
    ).rejects.toMatchObject({ response: { status: 404 } });
    expect(moduleState.byId[15]).toBeUndefined();
    expect(moduleState.selected).toBeNull();
    expect(moduleState.uiFlags.error).toBeNull();
  });

  it.each([
    ['sales_dashboard_index', 'show-first'],
    ['sales_dashboard_index', 'list-first'],
    ['sales_dashboard_board', 'show-first'],
    ['sales_dashboard_board', 'board-first'],
  ])(
    'preserves the Cable show history when %s refresh resolves %s',
    async (routeName, order) => {
      const moduleState = freshState();
      moduleState.accountId = 4;
      moduleState.list = [15];
      moduleState.selected = { id: 15, stageChanges: [{ id: 1 }] };
      moduleState.byId[15] = moduleState.selected;
      const rootState = { route: { name: routeName } };
      const commit = (type, payload) => mutations[type]?.(moduleState, payload);
      let resolveShow;
      let resolveRefresh;
      OpportunitiesAPI.show.mockReturnValue(
        new Promise(resolve => {
          resolveShow = resolve;
        })
      );
      if (routeName === 'sales_dashboard_index') {
        OpportunitiesAPI.getTasks.mockReturnValue(
          new Promise(resolve => {
            resolveRefresh = resolve;
          })
        );
      } else {
        OpportunitiesAPI.board.mockReturnValue(
          new Promise(resolve => {
            resolveRefresh = resolve;
          })
        );
      }
      const dispatch = (type, payload) => {
        const action = actions[type];
        return action
          ? action({ state: moduleState, commit, dispatch, rootState }, payload)
          : Promise.resolve();
      };
      const update = actions.handleUpdated(
        { state: moduleState, commit, dispatch },
        { account_id: 4, opportunity: { id: 15, status: 'won' } }
      );
      await vi.waitFor(() => {
        expect(OpportunitiesAPI.show).toHaveBeenCalled();
        expect(
          routeName === 'sales_dashboard_index'
            ? OpportunitiesAPI.getTasks
            : OpportunitiesAPI.board
        ).toHaveBeenCalled();
      });
      const showResponse = {
        data: {
          id: 15,
          status: 'won',
          stage_changes: [{ id: 2, actor_name: 'Real backend actor' }],
        },
      };
      const summaryResponse =
        routeName === 'sales_dashboard_index'
          ? {
              data: {
                payload: [{ id: 15, status: 'won', stage: { id: 22 } }],
                meta: { count: 1, current_page: 1 },
              },
            }
          : {
              data: {
                stages: [
                  {
                    id: 22,
                    name: 'Qualified',
                    kind: 'open',
                    opportunities: [
                      { id: 15, status: 'won', stage: { id: 22 } },
                    ],
                  },
                ],
              },
            };
      const resolveSummary = () => resolveRefresh(summaryResponse);
      if (order === 'show-first') {
        resolveShow(showResponse);
        await vi.waitFor(() =>
          expect(moduleState.byId[15].stageChanges).toEqual([
            { id: 2, actorName: 'Real backend actor' },
          ])
        );
        resolveSummary();
      } else {
        resolveSummary();
        if (routeName === 'sales_dashboard_index') {
          await vi.waitFor(() => expect(moduleState.meta.count).toBe(1));
        } else {
          await vi.waitFor(() => expect(moduleState.board[0]?.id).toBe(22));
        }
        resolveShow(showResponse);
      }
      await update;
      expect(getters.getById(moduleState)(15).stageChanges).toEqual([
        { id: 2, actorName: 'Real backend actor' },
      ]);
    }
  );

  it('surfaces list load failures for retry without replacing loaded records', async () => {
    const moduleState = freshState();
    moduleState.accountId = 6;
    const existing = { id: 9, status: 'open' };
    moduleState.byId[9] = existing;
    const commit = (type, payload) => mutations[type](moduleState, payload);
    const failure = {
      response: { status: 503, data: { error: 'unavailable' } },
    };
    OpportunitiesAPI.getTasks.mockRejectedValue(failure);
    await expect(
      actions.fetchList(
        { state: moduleState, commit },
        { accountId: 6, params: { page: 1 } }
      )
    ).rejects.toBe(failure);
    expect(moduleState.uiFlags.error).toBe(failure);
    expect(moduleState.byId[9]).toBe(existing);
  });

  it('keeps the server record unchanged when a transition returns 422', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    const existing = { id: 15, status: 'open', amount: '200.0' };
    moduleState.byId[15] = existing;
    OpportunitiesAPI.lose.mockRejectedValue({
      response: { status: 422, data: { error: 'lost_reason_required' } },
    });
    await expect(
      actions.transition(
        { state: moduleState, commit: vi.fn() },
        {
          accountId: 4,
          id: 15,
          action: 'lose',
          payload: { lost_reason_id: null },
        }
      )
    ).rejects.toMatchObject({ response: { status: 422 } });
    expect(moduleState.byId[15]).toBe(existing);
  });

  it('surfaces duplicate opportunity ID from server without fabricating a record', async () => {
    const moduleState = freshState();
    moduleState.accountId = 4;
    const duplicate = {
      response: {
        status: 422,
        data: { error: 'open_opportunity_exists', opportunity_id: 52 },
      },
    };
    OpportunitiesAPI.create.mockRejectedValue(duplicate);
    await expect(
      actions.create(
        { state: moduleState, commit: vi.fn() },
        {
          accountId: 4,
          payload: { contact_id: 12 },
        }
      )
    ).rejects.toBe(duplicate);
    expect(moduleState.byId[52]).toBeUndefined();
  });
});

describe('last closed contact opportunity', () => {
  it('chooses the latest closure across all pages instead of conversation activity order', async () => {
    const moduleState = freshState();
    moduleState.accountId = 8;
    const commit = (type, payload) => mutations[type](moduleState, payload);
    const older = { id: 1, status: 'won', closed_at: 10 };
    const newest = { id: 2, status: 'lost', closed_at: 20 };
    OpportunitiesAPI.getByContact
      .mockResolvedValueOnce({ data: { payload: [] } })
      .mockResolvedValueOnce({ data: { payload: [older], meta: { count: 2 } } })
      .mockResolvedValueOnce({
        data: { payload: [newest], meta: { count: 2 } },
      });
    OpportunitiesAPI.show.mockResolvedValue({ data: newest });
    await actions.fetchContactOpportunity(
      { state: moduleState, commit },
      { accountId: 8, contactId: 31 }
    );
    expect(OpportunitiesAPI.getByContact).toHaveBeenLastCalledWith(
      31,
      { page: 2 },
      expect.anything()
    );
    expect(moduleState.conversationRecord).toMatchObject({
      id: 2,
      closedAt: 20,
    });
  });
  it('ignores a delayed closed-sale page after switching accounts', async () => {
    const moduleState = freshState();
    moduleState.accountId = 8;
    const commit = (type, payload) => mutations[type](moduleState, payload);
    let resolvePage;
    OpportunitiesAPI.getByContact
      .mockResolvedValueOnce({ data: { payload: [] } })
      .mockImplementationOnce(
        () =>
          new Promise(resolve => {
            resolvePage = resolve;
          })
      );
    const request = actions.fetchContactOpportunity(
      { state: moduleState, commit },
      { accountId: 8, contactId: 31 }
    );
    await vi.waitFor(() => expect(resolvePage).toBeDefined());
    actions.setAccount({ state: moduleState, commit }, 9);
    resolvePage({
      data: {
        payload: [{ id: 2, status: 'won', closed_at: 20 }],
        meta: { count: 1 },
      },
    });
    await request;
    expect(moduleState.conversationRecord).toBeNull();
    expect(OpportunitiesAPI.show).not.toHaveBeenCalled();
  });
  it('paginates one open column with filters, deduplicates and preserves loaded rows on refresh', async () => {
    const moduleState = freshState();
    const commit = (type, payload) => mutations[type](moduleState, payload);
    await actions.setAccount({ state: moduleState, commit }, 9);
    const rows = Array.from({ length: 25 }, (_, index) => ({
      id: index + 1,
      contact: { id: index + 1 },
      stage: { id: 10, kind: 'open' },
    }));
    OpportunitiesAPI.board.mockResolvedValue({
      data: {
        stages: [{ id: 10, kind: 'open', count: 26, opportunities: rows }],
      },
    });
    OpportunitiesAPI.getTasks.mockResolvedValue({
      data: {
        payload: [rows[24], { ...rows[0], id: 26 }],
        meta: { count: 26 },
      },
    });
    await actions.fetchBoard(
      { state: moduleState, commit },
      { accountId: 9, params: { source: 'ad', assignee_id: 0 } }
    );
    moduleState.list = [888];
    await actions.loadBoardColumn(
      { state: moduleState, commit },
      { accountId: 9, stageId: 10 }
    );
    expect(OpportunitiesAPI.getTasks).toHaveBeenCalledWith(
      { source: 'ad', assignee_id: 0, stage_id: 10, status: 'open', page: 2 },
      expect.anything()
    );
    expect(moduleState.board[0].opportunities).toHaveLength(26);
    expect(moduleState.list).toEqual([888]);
    await actions.fetchBoard(
      { state: moduleState, commit },
      {
        accountId: 9,
        params: { source: 'ad', assignee_id: 0 },
        preservePages: true,
      }
    );
    expect(moduleState.board[0].opportunities).toHaveLength(26);
  });

  it('continues closed pagination past old rows ordered before recent sales', async () => {
    const moduleState = freshState();
    const commit = (type, payload) => mutations[type](moduleState, payload);
    await actions.setAccount({ state: moduleState, commit }, 9);
    const recent = Array.from({ length: 25 }, (_, index) => ({
      id: index + 1,
      contact: { id: index + 1 },
      stage: { id: 10, kind: 'lost' },
      closed_at: Math.floor(Date.now() / 1000) - 60,
    }));
    OpportunitiesAPI.board.mockResolvedValue({
      data: {
        stages: [{ id: 10, kind: 'lost', count: 26, opportunities: recent }],
      },
    });
    OpportunitiesAPI.getTasks
      .mockResolvedValueOnce({
        data: {
          payload: recent.map(row => ({
            ...row,
            id: row.id + 100,
            closed_at: 1,
          })),
          meta: { count: 51 },
        },
      })
      .mockResolvedValueOnce({ data: { payload: recent, meta: { count: 51 } } })
      .mockResolvedValueOnce({
        data: { payload: [{ ...recent[0], id: 26 }], meta: { count: 51 } },
      });
    await actions.fetchBoard({ state: moduleState, commit }, { accountId: 9 });
    await actions.loadBoardColumn(
      { state: moduleState, commit },
      { accountId: 9, stageId: 10 }
    );
    expect(
      OpportunitiesAPI.getTasks.mock.calls.map(([params]) => params.page)
    ).toEqual([1, 2, 3]);
    expect(moduleState.board[0].opportunities.map(row => row.id)).toEqual(
      Array.from({ length: 26 }, (_, index) => index + 1)
    );
    expect(moduleState.byId[101]).toBeUndefined();
    expect(moduleState.board[0].hasMore).toBe(false);
  });
  it('moves the board immediately and restores it if the server rejects the move', async () => {
    const moduleState = freshState();
    const commit = (type, payload) => mutations[type](moduleState, payload);
    await actions.setAccount({ state: moduleState, commit }, 9);
    const record = {
      id: 11,
      contact: { id: 5 },
      stage: { id: 1, kind: 'open' },
      amount: '0.10',
    };
    const columns = [
      {
        id: 1,
        kind: 'open',
        count: 1,
        amountTotal: '0.10',
        opportunities: [record],
      },
      {
        id: 2,
        name: 'Quote',
        kind: 'open',
        count: 0,
        amountTotal: '0.20',
        opportunities: [],
      },
    ];
    mutations.SET_OPPORTUNITIES_BOARD(moduleState, columns);
    const dispatch = vi.fn(() => Promise.resolve());
    let rejectMove;
    OpportunitiesAPI.move.mockImplementationOnce(
      () =>
        new Promise((resolve, reject) => {
          rejectMove = reject;
        })
    );
    const pending = actions.transition(
      { state: moduleState, commit, dispatch },
      {
        accountId: 9,
        id: 11,
        action: 'move',
        payload: { pipeline_stage_id: 2, reason: 'drag' },
      }
    );
    expect(moduleState.board[0].opportunities).toHaveLength(0);
    expect(moduleState.board[1].opportunities[0].id).toBe(11);
    expect(moduleState.board[1].amountTotal).toBe('0.30');
    rejectMove(new Error('server rejected'));
    await expect(pending).rejects.toThrow('server rejected');
    expect(moduleState.board).toEqual(columns);
    expect(dispatch).toHaveBeenCalledWith('refreshCurrentView');
  });

  it('keeps the sale open in the panel when the refreshed board does not list it', () => {
    const moduleState = freshState();
    mutations.SET_OPPORTUNITIES_RECORD(moduleState, { id: 40, amount: '5.00' });
    mutations.SET_OPPORTUNITIES_RECORD(moduleState, { id: 41, amount: '6.00' });
    mutations.SET_OPPORTUNITIES_SELECTED(moduleState, moduleState.byId[40]);
    mutations.SET_OPPORTUNITIES_BOARD(moduleState, [
      { id: 1, kind: 'open', count: 0, opportunities: [] },
    ]);
    expect(getters.getById(moduleState)(40)).toMatchObject({ amount: '5.00' });
    expect(getters.getById(moduleState)(41)).toBeNull();
  });

  it('keeps every loaded list page when the list refreshes', async () => {
    const moduleState = freshState();
    moduleState.accountId = 9;
    moduleState.listQuery = { page: 1, source: 'ad' };
    moduleState.meta = { count: 60, currentPage: 2 };
    const commit = (type, payload) => mutations[type](moduleState, payload);
    OpportunitiesAPI.getTasks.mockReset();
    OpportunitiesAPI.getTasks.mockImplementation(({ page }) =>
      Promise.resolve({
        data: {
          payload: Array.from({ length: 25 }, (_, index) => ({
            id: (page - 1) * 25 + index + 1,
          })),
          meta: { count: 60, current_page: page },
        },
      })
    );
    const dispatch = (type, payload) =>
      actions[type]({ state: moduleState, commit }, payload);
    await actions.refreshCurrentView({
      state: moduleState,
      dispatch,
      rootState: { route: { name: 'sales_dashboard_index' } },
    });
    expect(moduleState.list).toHaveLength(50);
    expect(moduleState.meta).toEqual({ count: 60, currentPage: 2 });
    expect(OpportunitiesAPI.getTasks).toHaveBeenLastCalledWith(
      { page: 2, source: 'ad' },
      expect.anything()
    );
  });

  describe('when the person can no longer see an open sale', () => {
    const gone = status => ({ response: { status } });
    const openSale = () => {
      const moduleState = freshState();
      moduleState.accountId = 4;
      const commit = (type, payload) => mutations[type]?.(moduleState, payload);
      const context = {
        state: moduleState,
        commit,
        rootState: { route: { name: 'inbox_conversation' } },
      };
      context.dispatch = (type, payload) => actions[type](context, payload);
      const sale = {
        id: 15,
        status: 'open',
        conversationId: 70,
        contact: { id: 12, name: 'Hidden' },
        stage: { id: 1 },
      };
      moduleState.list = [15];
      commit('SET_OPPORTUNITIES_BOARD', [
        { id: 1, kind: 'open', count: 1, opportunities: [sale] },
      ]);
      commit('SET_OPPORTUNITIES_SELECTED', sale);
      commit('SET_OPPORTUNITY_CONVERSATION_RECORD', sale);
      commit('SET_OPPORTUNITIES_CURRENT_CONTACT', 12);
      return { moduleState, context };
    };
    const expectNothingLeft = moduleState => {
      expect(getters.getById(moduleState)(15)).toBeNull();
      expect(moduleState.selected).toBeNull();
      expect(moduleState.conversationRecord).toBeNull();
      expect(moduleState.list).toEqual([]);
      expect(JSON.stringify(moduleState)).not.toContain('Hidden');
    };

    it.each([403, 404])(
      'forgets it everywhere on an invalidation answered with %s',
      async status => {
        const { moduleState, context } = openSale();
        OpportunitiesAPI.show.mockRejectedValue(gone(status));
        OpportunitiesAPI.getByContact.mockResolvedValue({
          data: { payload: [], meta: { count: 0 } },
        });
        await actions.handleInvalidated(context, {
          account_id: 4,
          conversation_id: 70,
          access_changed: true,
        });
        expectNothingLeft(moduleState);
      }
    );

    it('checks again when the inboxes or teams of the account change', async () => {
      const { moduleState, context } = openSale();
      OpportunitiesAPI.show.mockRejectedValue(gone(404));
      OpportunitiesAPI.getByContact.mockResolvedValue({
        data: { payload: [], meta: { count: 0 } },
      });
      await actions.revalidate(context);
      expectNothingLeft(moduleState);
    });

    it.each(['update', 'transition'])(
      'forgets it when %s is refused',
      async name => {
        const { moduleState, context } = openSale();
        OpportunitiesAPI.update.mockRejectedValue(gone(404));
        OpportunitiesAPI.win.mockRejectedValue(gone(404));
        await expect(
          actions[name](context, {
            accountId: 4,
            id: 15,
            action: 'win',
            payload: {},
          })
        ).rejects.toMatchObject(gone(404));
        expectNothingLeft(moduleState);
      }
    );

    it.each([
      ['detail', 403],
      ['detail', 404],
      ['list', 403],
      ['list', 404],
    ])(
      'empties the chat panel when its %s answers %s',
      async (step, status) => {
        const { moduleState, context } = openSale();
        context.commit('SET_OPPORTUNITIES_SELECTED', null);
        OpportunitiesAPI.getByContact.mockReset();
        if (step === 'list')
          OpportunitiesAPI.getByContact.mockRejectedValue(gone(status));
        else
          OpportunitiesAPI.getByContact.mockResolvedValue({
            data: { payload: [{ id: 15, status: 'open' }] },
          });
        OpportunitiesAPI.show.mockRejectedValue(gone(status));
        await expect(
          actions.fetchContactOpportunity(context, {
            accountId: 4,
            contactId: 12,
          })
        ).resolves.toBeNull();
        expectNothingLeft(moduleState);
        expect(moduleState.uiFlags.conversationError).toBeNull();
      }
    );

    it('keeps another sale the person can still see', async () => {
      const { moduleState, context } = openSale();
      OpportunitiesAPI.getByContact.mockReset();
      OpportunitiesAPI.getByContact.mockResolvedValue({
        data: {
          payload: [
            { id: 16, status: 'open' },
            { id: 15, status: 'open' },
          ],
        },
      });
      OpportunitiesAPI.show.mockRejectedValue(gone(404));
      await actions.fetchContactOpportunity(context, {
        accountId: 4,
        contactId: 12,
      });
      expect(getters.getById(moduleState)(16)).toBeNull();
      expect(getters.getConversationOpportunity(moduleState).id).toBe(15);
    });

    it('drops the sale on screen when the list no longer includes it', async () => {
      const { moduleState, context } = openSale();
      OpportunitiesAPI.getByContact.mockReset();
      OpportunitiesAPI.getByContact.mockResolvedValue({
        data: { payload: [{ id: 16, status: 'open' }] },
      });
      OpportunitiesAPI.show.mockRejectedValue(gone(404));
      await actions.fetchContactOpportunity(context, {
        accountId: 4,
        contactId: 12,
      });
      expectNothingLeft(moduleState);
    });

    it('drops the hidden sale when only an older one is still visible', async () => {
      const { moduleState, context } = openSale();
      const older = {
        id: 9,
        status: 'won',
        closed_at: 10,
        contact: { id: 12, name: 'Hid' },
      };
      OpportunitiesAPI.getByContact.mockReset();
      OpportunitiesAPI.getByContact
        .mockResolvedValueOnce({ data: { payload: [] } })
        .mockResolvedValueOnce({
          data: { payload: [older], meta: { count: 1 } },
        });
      OpportunitiesAPI.show.mockResolvedValue({ data: older });
      await actions.fetchContactOpportunity(context, {
        accountId: 4,
        contactId: 12,
      });
      expect(getters.getById(moduleState)(15)).toBeNull();
      expect(getters.getConversationOpportunity(moduleState).id).toBe(9);
    });

    it.each([
      ['fetchList', OpportunitiesAPI.getTasks],
      ['fetchBoard', OpportunitiesAPI.board],
      ['fetchPipeline', SalesPipelineAPI.get],
    ])('clears every sale when %s is refused', async (name, api) => {
      const { moduleState, context } = openSale();
      api.mockRejectedValueOnce(gone(403));
      await expect(
        actions[name](context, { accountId: 4 })
      ).rejects.toMatchObject(gone(403));
      expectNothingLeft(moduleState);
      expect(moduleState.board).toEqual([]);
    });

    it('clears every sale when more cards are refused', async () => {
      const { moduleState, context } = openSale();
      moduleState.board[0].count = 30;
      moduleState.board[0].nextPage = 2;
      OpportunitiesAPI.getTasks.mockRejectedValueOnce(gone(403));
      await expect(
        actions.loadBoardColumn(context, { accountId: 4, stageId: 1 })
      ).rejects.toMatchObject(gone(403));
      expectNothingLeft(moduleState);
    });

    it('leaves the sales of other conversations and accounts alone', async () => {
      const { moduleState, context } = openSale();
      OpportunitiesAPI.show.mockClear();
      await actions.handleInvalidated(context, {
        account_id: 4,
        conversation_id: 71,
        access_changed: true,
      });
      await actions.handleInvalidated(context, {
        account_id: 5,
        access_changed: true,
      });
      expect(OpportunitiesAPI.show).not.toHaveBeenCalled();
      expect(moduleState.selected.id).toBe(15);
    });
  });

  it('gathers realtime events into one reload at a time', async () => {
    vi.useFakeTimers();
    try {
      actions.cancelRequests();
      let finishReload;
      const reload = vi.fn(
        () =>
          new Promise(resolve => {
            finishReload = resolve;
          })
      );
      const dispatch = type =>
        type === 'refreshCurrentView'
          ? reload()
          : actions.refreshFromCable({ dispatch });
      const first = dispatch('refreshFromCable');
      await dispatch('refreshFromCable');
      await dispatch('refreshFromCable');
      expect(reload).toHaveBeenCalledTimes(1);
      finishReload();
      await first;
      await vi.advanceTimersByTimeAsync(1000);
      expect(reload).toHaveBeenCalledTimes(2);
      finishReload();
      await vi.advanceTimersByTimeAsync(5000);
      expect(reload).toHaveBeenCalledTimes(2);
    } finally {
      actions.cancelRequests();
      vi.useRealTimers();
    }
  });
});
