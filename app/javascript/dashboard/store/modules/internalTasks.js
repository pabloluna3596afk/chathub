import InternalTasksAPI from '../../api/internalTasks';
import TaskTemplatesAPI from '../../api/taskTemplates';
import camelcaseKeys from 'camelcase-keys';
import { useAbortableRequest } from '../../composables/useAbortableRequest';
import { TASK_TAB_TYPE, OPEN_TASK_STATUSES } from '../../helper/internalTaskUi';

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

export const state = {
  conversationRecords: {},
  accountRecords: [],
  hasFetchedAccountTasks: false,
  total: 0,
  timezone: 'UTC',
  myOpenCount: 0,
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
    const accountId = rootGetters.getCurrentAccountId;
    const account = rootGetters['accounts/getAccount'](accountId);
    const membership = rootGetters.getCurrentUser.accounts.find(
      item => item.id === accountId
    );
    return (
      account.reporting_timezone ||
      membership?.reporting_timezone ||
      _state.timezone
    );
  },
  getTotal: _state => _state.total,
  getGroupCounts: _state => _state.groupCounts,
  getUIFlags: _state => _state.uiFlags,
  getMyOpenTaskCount: _state => _state.myOpenCount,
};

const upsertTaskRecord = (_state, { conversationId, data }) => {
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
  quiet = false
) => {
  if (!quiet) commit(SET_UI_FLAG, { isFetchingList: true });
  try {
    const response = await listRequest.run(signal =>
      InternalTasksAPI.getTasks(params, { signal })
    );
    if (!response) return;
    commit(SET_ACCOUNT_TASKS, {
      data: response.data,
      total: Number(
        response.headers?.['x-total-count'] ?? response.data.length
      ),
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

  async fetchTask({ commit }, { taskId }) {
    commit(SET_UI_FLAG, { isFetchingTask: true });
    commit(CLEAR_SELECTED_TASK);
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

  async updateTask({ commit, dispatch }, { taskId, conversationId, payload }) {
    commit(SET_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await InternalTasksAPI.update(taskId, payload);
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      return data;
    } finally {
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
    { commit, dispatch },
    { taskId, conversationId, metadata, comment }
  ) {
    commit(SET_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await InternalTasksAPI.complete(taskId, {
        metadata,
        comment,
      });
      commit(UPDATE_TASK, { conversationId, data });
      dispatch('refreshAccountTasks');
      return data;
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
    return loadAccountTasks({ commit, dispatch }, params, true);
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
    _state.conversationRecords = {
      ..._state.conversationRecords,
      [conversationId]: data,
    };
  },
  [SET_ACCOUNT_TASKS](_state, { data, total = data.length }) {
    _state.accountRecords = data;
    _state.hasFetchedAccountTasks = true;
    _state.total = total;
  },
  [SET_SUMMARY](_state, data) {
    _state.timezone = data.timezone;
    _state.myOpenCount = data.open_mine;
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
  [UPDATE_TASK](_state, { conversationId, data }) {
    upsertTaskRecord(_state, { conversationId, data });
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
