import InternalTasksAPI from '../../api/internalTasks';
import TaskTemplatesAPI from '../../api/taskTemplates';
import camelcaseKeys from 'camelcase-keys';
import { useAbortableRequest } from '../../composables/useAbortableRequest';
import {
  TASK_TAB_TYPE,
  OPEN_TASK_STATUSES,
  TASK_UNDO_DURATION,
} from '../../helper/internalTaskUi';

const SET_UI_FLAG = 'SET_INTERNAL_TASKS_UI_FLAG';
const SET_CONVERSATION_TASKS = 'SET_CONVERSATION_TASKS';
const SET_ACCOUNT_TASKS = 'SET_ACCOUNT_TASKS';
const SET_LIST_QUERY = 'SET_LIST_QUERY';
const SET_TASK_TEMPLATES = 'SET_TASK_TEMPLATES';
const SET_SELECTED_TASK = 'SET_SELECTED_TASK';
const SET_TAB_COUNTS = 'SET_TAB_COUNTS';
const ADD_CONVERSATION_TASK = 'ADD_CONVERSATION_TASK';
const UPDATE_TASK = 'UPDATE_TASK';
const CLEAR_SELECTED_TASK = 'CLEAR_INTERNAL_TASKS_SELECTED';
const SET_SUMMARY = 'SET_INTERNAL_TASK_SUMMARY';
const REMOVE_TASK = 'REMOVE_INTERNAL_TASK';
const listRequest = useAbortableRequest();
const summaryRequest = useAbortableRequest();
const detailRequest = useAbortableRequest();
const completionTimers = new Map();
const pendingEdits = new Set();
const acknowledgeTaskFields = data => {
  pendingEdits.forEach(edit => {
    if (edit.taskId !== data.id) return;
    Object.keys(edit.patch).forEach(key => {
      if (Object.hasOwn(data, key)) edit.confirmed[key] = data[key];
    });
  });
};
const releaseRetention = (_state, id) => {
  _state.retainedTaskIds = _state.retainedTaskIds.filter(value => value !== id);
  clearTimeout(completionTimers.get(id));
  completionTimers.delete(id);
};
const clearRetentions = _state => {
  completionTimers.forEach(clearTimeout);
  completionTimers.clear();
  _state.retainedTaskIds = [];
};

const retainCompletion = (commit, moduleState, taskId) => {
  if (
    moduleState.isListMounted &&
    moduleState.accountRecords.some(task => task.id === taskId)
  ) {
    commit('RETAIN_TASK', taskId);
  }
};
const scheduleCompletionRelease = (
  { commit, dispatch, state: moduleState },
  taskId
) => {
  if (!moduleState.retainedTaskIds.includes(taskId)) return;
  clearTimeout(completionTimers.get(taskId));
  completionTimers.set(
    taskId,
    setTimeout(() => {
      commit('RELEASE_TASK', taskId);
      dispatch('refreshAccountTasks');
    }, TASK_UNDO_DURATION)
  );
};

export const state = {
  conversationRecords: {},
  accountRecords: [],
  retainedTaskIds: [],
  loadedPages: 1,
  isListMounted: false,
  hasFetchedAccountTasks: false,
  total: 0,
  timezone: 'UTC',
  myOpenCount: 0,
  myAttention: { overdue: 0, urgent: 0, next_due_at: null },
  groupCounts: {},
  listQuery: {},
  selectedTaskRecord: null,
  tabCounts: {
    [TASK_TAB_TYPE.MINE]: 0,
    [TASK_TAB_TYPE.UNCLAIMED]: 0,
    [TASK_TAB_TYPE.ALL]: 0,
  },
  templates: [],
  uiFlags: {
    isFetchingList: false,
    isFetchingTask: false,
    isCreating: false,
    isUpdating: false,
  },
};

export const getters = {
  getConversationTasks: _state => conversationId =>
    camelcaseKeys(_state.conversationRecords[conversationId] || [], {
      deep: true,
    }),
  getAccountTasks: _state =>
    camelcaseKeys(_state.accountRecords, { deep: true }),
  getTaskById: _state => taskId => {
    const id = Number(taskId);
    const fromList = _state.accountRecords.find(task => task.id === id);
    if (fromList) return camelcaseKeys(fromList, { deep: true });
    if (_state.selectedTaskRecord?.id === id) {
      return camelcaseKeys(_state.selectedTaskRecord, { deep: true });
    }
    return null;
  },
  getSelectedTask: _state =>
    _state.selectedTaskRecord
      ? camelcaseKeys(_state.selectedTaskRecord, { deep: true })
      : null,
  getTaskTemplates: _state => camelcaseKeys(_state.templates, { deep: true }),
  getTabCounts: _state => _state.tabCounts,
  getTimezone: (_state, _getters, _rootState, rootGetters) => {
    return (
      rootGetters['accounts/getTimezone'](rootGetters.getCurrentAccountId) ||
      _state.timezone
    );
  },
  getTotal: _state => _state.total,
  getGroupCounts: _state => _state.groupCounts,
  getUIFlags: _state => _state.uiFlags,
  getMyOpenTaskCount: _state => _state.myOpenCount,
  getMyTaskAttention: _state => _state.myAttention,
  getMyTaskCountTone: _state =>
    _state.myAttention.overdue || _state.myAttention.urgent
      ? 'danger'
      : 'default',
};

const upsertTaskRecord = (
  _state,
  { conversationId, data, optimistic = false }
) => {
  if (!optimistic) acknowledgeTaskFields(data);
  if (
    !optimistic &&
    data.status &&
    data.status !== 'completed' &&
    _state.retainedTaskIds.includes(data.id)
  ) {
    releaseRetention(_state, data.id);
  }
  const accountIndex = _state.accountRecords.findIndex(
    task => task.id === data.id
  );
  if (accountIndex >= 0) {
    _state.accountRecords.splice(accountIndex, 1, {
      ..._state.accountRecords[accountIndex],
      ...data,
    });
  }
  conversationId = conversationId || data.conversation?.id;
  if (conversationId) {
    const existing = _state.conversationRecords[conversationId] || [];
    const index = existing.findIndex(task => task.id === data.id);
    if (OPEN_TASK_STATUSES.includes(data.status)) {
      if (index >= 0) {
        const next = [...existing];
        next[index] = data;
        _state.conversationRecords[conversationId] = next;
      } else {
        _state.conversationRecords[conversationId] = [data, ...existing];
      }
    } else {
      _state.conversationRecords[conversationId] = existing.filter(
        task => task.id !== data.id
      );
    }
  }

  if (_state.selectedTaskRecord?.id === data.id) {
    _state.selectedTaskRecord = { ..._state.selectedTaskRecord, ...data };
  }
};

const loadAccountTasks = async (
  { commit, dispatch },
  params,
  quiet = false,
  pages = 1
) => {
  if (!quiet) commit(SET_UI_FLAG, { isFetchingList: true });
  try {
    const response = await listRequest.run(async signal => {
      const responses = await Promise.all(
        Array.from({ length: pages }, (_, index) =>
          InternalTasksAPI.getTasks(
            pages > 1 ? { ...params, page: index + 1 } : params,
            { signal }
          )
        )
      );
      return { ...responses[0], data: responses.flatMap(item => item.data) };
    });
    if (!response) return;
    commit(SET_ACCOUNT_TASKS, {
      data: response.data,
      total: Number(
        response.headers?.['x-total-count'] ?? response.data.length
      ),
      pages,
    });
    await dispatch('fetchTabCounts');
  } finally {
    commit(SET_UI_FLAG, { isFetchingList: listRequest.isPending.value });
  }
};

export const actions = {
  async fetchConversationTasks({ commit }, { conversationId }) {
    commit(SET_UI_FLAG, { isFetchingList: true });
    try {
      const { data } = await InternalTasksAPI.getByConversation(conversationId);
      commit(SET_CONVERSATION_TASKS, { conversationId, data });
    } finally {
      commit(SET_UI_FLAG, { isFetchingList: false });
    }
  },

  async createConversationTask(
    { commit, dispatch },
    { conversationId, contactId, payload }
  ) {
    commit(SET_UI_FLAG, { isCreating: true });
    try {
      const { data } = conversationId
        ? await InternalTasksAPI.createForConversation(conversationId, payload)
        : await InternalTasksAPI.createForContact(contactId, payload);
      commit(ADD_CONVERSATION_TASK, {
        conversationId: data.conversation?.id || conversationId,
        data,
      });
      dispatch('refreshAccountTasks');
      return data;
    } finally {
      commit(SET_UI_FLAG, { isCreating: false });
    }
  },

  async fetchAccountTasks({ commit, dispatch }, params = {}) {
    commit(SET_LIST_QUERY, params);
    return loadAccountTasks({ commit, dispatch }, params);
  },

  async fetchTabCounts({ commit, state: moduleState }) {
    const params = { ...moduleState.listQuery };
    delete params.page;
    const response = await summaryRequest.run(signal =>
      InternalTasksAPI.getSummary(params, { signal })
    );
    if (!response) return;
    commit(SET_TAB_COUNTS, response.data.counts);
    commit(SET_SUMMARY, response.data);
  },

  async fetchTask({ commit, state: moduleState }, { taskId }) {
    commit(SET_UI_FLAG, { isFetchingTask: true });
    const listedTask = moduleState.accountRecords.find(
      item => item.id === Number(taskId)
    );
    commit(SET_SELECTED_TASK, { data: listedTask || null });
    try {
      const response = await detailRequest.run(signal =>
        InternalTasksAPI.get(taskId, { signal })
      );
      if (!response) return null;
      const { data } = response;
      commit(SET_SELECTED_TASK, { data });
      commit(UPDATE_TASK, { data });
      return camelcaseKeys(data, { deep: true });
    } finally {
      commit(SET_UI_FLAG, { isFetchingTask: detailRequest.isPending.value });
    }
  },

  async updateTask(
    { commit, dispatch, state: moduleState },
    { taskId, conversationId, payload, optimisticData }
  ) {
    commit(SET_UI_FLAG, { isUpdating: true });
    const completing = payload.status === 'completed';
    if (completing) retainCompletion(commit, moduleState, taskId);
    const previous =
      moduleState.accountRecords.find(task => task.id === taskId) ||
      (moduleState.selectedTaskRecord?.id === taskId
        ? moduleState.selectedTaskRecord
        : moduleState.conversationRecords[conversationId]?.find(
            task => task.id === taskId
          ));
    const patch = Object.fromEntries(
      Object.entries(optimisticData || {}).filter(
        ([key, value]) => key !== 'id' && !Object.is(previous?.[key], value)
      )
    );
    if (optimisticData)
      commit(UPDATE_TASK, {
        conversationId,
        data: { ...previous, ...patch, id: taskId },
        optimistic: true,
      });
    const pendingEdit = { taskId, patch, confirmed: {} };
    pendingEdits.add(pendingEdit);
    try {
      const { data } = await InternalTasksAPI.update(taskId, payload);
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      if (completing)
        scheduleCompletionRelease(
          { commit, dispatch, state: moduleState },
          taskId
        );
      return data;
    } catch (error) {
      if (optimisticData && previous)
        commit('ROLLBACK_TASK', {
          taskId,
          previous: { ...previous, ...pendingEdit.confirmed },
          patch,
        });
      if (completing) commit('RELEASE_TASK', taskId);
      throw error;
    } finally {
      pendingEdits.delete(pendingEdit);
      commit(SET_UI_FLAG, { isUpdating: false });
    }
  },

  async addTaskComment({ commit }, { taskId, conversationId, comment }) {
    commit(SET_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await InternalTasksAPI.addComment(taskId, comment);
      commit(UPDATE_TASK, { conversationId, data });
      return data;
    } finally {
      commit(SET_UI_FLAG, { isUpdating: false });
    }
  },

  async fetchTaskTemplates({ commit }) {
    const { data } = await TaskTemplatesAPI.get();
    commit(SET_TASK_TEMPLATES, { data });
  },

  async claimTask({ commit, dispatch }, { taskId, conversationId }) {
    commit(SET_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await InternalTasksAPI.claim(taskId);
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      return data;
    } catch (error) {
      if (error?.response?.status === 409) {
        if (conversationId) {
          dispatch('fetchConversationTasks', { conversationId });
        }
        dispatch('fetchTask', { taskId }).catch(() => {});
        dispatch('refreshAccountTasks');
      }
      throw error;
    } finally {
      commit(SET_UI_FLAG, { isUpdating: false });
      if (conversationId) {
        dispatch('fetchConversationTasks', { conversationId });
      }
    }
  },

  async startTask({ commit, dispatch }, { taskId, conversationId }) {
    commit(SET_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await InternalTasksAPI.start(taskId);
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      return data;
    } finally {
      commit(SET_UI_FLAG, { isUpdating: false });
    }
  },

  async completeTask(
    { commit, dispatch, state: moduleState },
    { taskId, conversationId, metadata, comment }
  ) {
    commit(SET_UI_FLAG, { isUpdating: true });
    retainCompletion(commit, moduleState, taskId);
    try {
      const { data } = await InternalTasksAPI.complete(taskId, {
        metadata,
        comment,
      });
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      scheduleCompletionRelease(
        { commit, dispatch, state: moduleState },
        taskId
      );
      return data;
    } catch (error) {
      commit('RELEASE_TASK', taskId);
      dispatch('refreshAccountTasks');
      throw error;
    } finally {
      commit(SET_UI_FLAG, { isUpdating: false });
    }
  },

  handleTaskCreated({ commit, dispatch }, payload) {
    const task = payload.internal_task;
    if (!task) return;
    commit(UPDATE_TASK, { data: task });
    dispatch('refreshAccountTasks');
  },

  handleTaskUpdated({ commit, dispatch, state: moduleState }, payload) {
    const task = payload.internal_task;
    if (!task) return;
    commit(UPDATE_TASK, { data: task });
    if (moduleState.selectedTaskRecord?.id === task.id) {
      commit(SET_SELECTED_TASK, {
        data: { ...moduleState.selectedTaskRecord, ...task },
      });
    }
    dispatch('refreshAccountTasks');
  },

  async refreshAccountTasks({ commit, dispatch, state: moduleState }) {
    const params = moduleState.listQuery || {};
    if (!moduleState.hasFetchedAccountTasks) {
      dispatch('fetchTabCounts');
      return null;
    }
    return loadAccountTasks(
      { commit, dispatch },
      params,
      true,
      moduleState.loadedPages
    );
  },

  async undoTask(
    { commit, dispatch },
    { taskId, completionEventId, conversationId }
  ) {
    commit(SET_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await InternalTasksAPI.undo(taskId, completionEventId);
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      return data;
    } finally {
      commit(SET_UI_FLAG, { isUpdating: false });
    }
  },

  handleTaskRemoved({ commit, dispatch }, payload) {
    commit(REMOVE_TASK, payload.task_id);
    dispatch('refreshAccountTasks');
  },

  clearSelectedState({ commit }) {
    commit(CLEAR_SELECTED_TASK);
  },
};

export const mutations = {
  [SET_UI_FLAG](_state, data) {
    _state.uiFlags = { ..._state.uiFlags, ...data };
  },
  [SET_CONVERSATION_TASKS](_state, { conversationId, data }) {
    data.forEach(acknowledgeTaskFields);
    _state.conversationRecords = {
      ..._state.conversationRecords,
      [conversationId]: data,
    };
  },
  [SET_ACCOUNT_TASKS](_state, { data, total = data.length, pages = 1 }) {
    data.forEach(acknowledgeTaskFields);
    const retained = _state.accountRecords.filter(
      task =>
        _state.retainedTaskIds.includes(task.id) &&
        !data.some(item => item.id === task.id)
    );
    _state.accountRecords = [...data, ...retained];
    _state.loadedPages = pages;
    _state.hasFetchedAccountTasks = true;
    _state.total = total;
  },
  [SET_SUMMARY](_state, data) {
    _state.timezone = data.timezone;
    _state.myOpenCount = data.open_mine;
    _state.myAttention = data.mine_attention;
    _state.groupCounts = data.groups;
  },
  [REMOVE_TASK](_state, id) {
    _state.accountRecords = _state.accountRecords.filter(
      task => task.id !== id
    );
    Object.keys(_state.conversationRecords).forEach(key => {
      _state.conversationRecords[key] = _state.conversationRecords[key].filter(
        task => task.id !== id
      );
    });
    if (_state.selectedTaskRecord?.id === id) _state.selectedTaskRecord = null;
  },
  [SET_LIST_QUERY](_state, params) {
    _state.listQuery = { ...params };
  },
  RETAIN_TASK(_state, id) {
    if (!_state.retainedTaskIds.includes(id)) _state.retainedTaskIds.push(id);
  },
  RELEASE_TASK(_state, id) {
    releaseRetention(_state, id);
  },
  CLEAR_RETAINED_TASKS(_state) {
    clearRetentions(_state);
  },
  SET_LIST_MOUNTED(_state, value) {
    _state.isListMounted = value;
    if (!value) clearRetentions(_state);
  },
  [SET_SELECTED_TASK](_state, { data }) {
    _state.selectedTaskRecord = data;
  },
  [CLEAR_SELECTED_TASK](_state) {
    _state.selectedTaskRecord = null;
  },
  [SET_TAB_COUNTS](_state, counts) {
    _state.tabCounts = { ..._state.tabCounts, ...counts };
  },
  [SET_TASK_TEMPLATES](_state, { data }) {
    _state.templates = data;
  },
  [ADD_CONVERSATION_TASK](_state, { conversationId, data }) {
    const existing = _state.conversationRecords[conversationId] || [];
    _state.conversationRecords[conversationId] = [data, ...existing];
  },
  ROLLBACK_TASK(_state, { taskId, previous, patch }) {
    const records = [
      ..._state.accountRecords,
      _state.selectedTaskRecord,
      ...Object.values(_state.conversationRecords).flat(),
    ];
    records
      .filter(task => task?.id === taskId)
      .forEach(task => {
        Object.entries(patch).forEach(([key, value]) => {
          if (Object.is(task[key], value)) task[key] = previous[key];
        });
      });
  },
  [UPDATE_TASK](_state, { conversationId, data, optimistic }) {
    upsertTaskRecord(_state, { conversationId, data, optimistic });
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
