import types from '../mutation-types';
import BulkActionsAPI from '../../api/bulkActions';

const CONVERSATION_BATCH_SIZE = 200;

export const state = {
  selectedConversationIds: [],
  results: [],
  uiFlags: {
    isUpdating: false,
  },
};

export const getters = {
  getUIFlags(_state) {
    return _state.uiFlags;
  },
  getResults: _state => _state.results,
  getSelectedConversationIds(_state) {
    return _state.selectedConversationIds;
  },
};

export const actions = {
  async assignAgent(
    { commit, state: currentState, dispatch },
    { ids, agentId, assigneeType }
  ) {
    if (currentState.uiFlags.isUpdating) return undefined;
    commit(types.SET_BULK_ACTIONS_FLAG, { isUpdating: true });
    const results = [];
    try {
      // Keep assignment requests sequential to avoid flooding the API for long selections.
      // eslint-disable-next-line no-restricted-syntax
      for (const id of ids) {
        try {
          // eslint-disable-next-line no-await-in-loop
          await dispatch(
            'assignAgent',
            {
              conversationId: id,
              agentId,
              ...(agentId ? { assigneeType } : {}),
            },
            { root: true }
          );
          results.push({ id, status: 'updated' });
        } catch {
          results.push({ id, status: 'failed' });
        }
      }
      commit('setResults', results);
      return { results };
    } finally {
      commit(types.SET_BULK_ACTIONS_FLAG, { isUpdating: false });
    }
  },
  process: async function processAction(
    { commit, state: currentState },
    payload
  ) {
    if (currentState.uiFlags.isUpdating) return undefined;
    commit(types.SET_BULK_ACTIONS_FLAG, { isUpdating: true });
    try {
      const reported = payload.type === 'Conversation';
      if (reported) {
        const results = [];
        for (
          let offset = 0;
          offset < payload.ids.length;
          offset += CONVERSATION_BATCH_SIZE
        ) {
          // eslint-disable-next-line no-await-in-loop
          const { data } = await BulkActionsAPI.create({
            ...payload,
            ids: payload.ids.slice(offset, offset + CONVERSATION_BATCH_SIZE),
            report_results: true,
          });
          results.push(...data.results);
          commit('setResults', [...results]);
        }
        return { results };
      }
      const { data } = await BulkActionsAPI.create({
        ...payload,
      });
      return data;
    } catch (error) {
      throw new Error(error);
    } finally {
      commit(types.SET_BULK_ACTIONS_FLAG, { isUpdating: false });
    }
  },
  setSelectedConversationIds({ commit }, id) {
    commit(types.SET_SELECTED_CONVERSATION_IDS, id);
  },
  removeSelectedConversationIds({ commit }, id) {
    commit(types.REMOVE_SELECTED_CONVERSATION_IDS, id);
  },
  clearSelectedConversationIds({ commit }) {
    commit(types.CLEAR_SELECTED_CONVERSATION_IDS);
  },
  clearResults({ commit }) {
    commit('setResults', []);
  },
};

export const mutations = {
  setResults(_state, results) {
    _state.results = results;
    const succeeded = new Set(
      results.filter(item => item.status === 'updated').map(item => item.id)
    );
    _state.selectedConversationIds = _state.selectedConversationIds.filter(
      id => !succeeded.has(id)
    );
  },
  [types.SET_BULK_ACTIONS_FLAG](_state, data) {
    _state.uiFlags = {
      ..._state.uiFlags,
      ...data,
    };
  },
  [types.SET_SELECTED_CONVERSATION_IDS](_state, ids) {
    // Check if ids is an array, if not, convert it to an array
    const idsArray = Array.isArray(ids) ? ids : [ids];

    // Concatenate the new IDs ensuring no duplicates
    _state.selectedConversationIds = [
      ...new Set([..._state.selectedConversationIds, ...idsArray]),
    ];
  },
  [types.REMOVE_SELECTED_CONVERSATION_IDS](_state, id) {
    _state.selectedConversationIds = _state.selectedConversationIds.filter(
      item => item !== id
    );
  },
  [types.CLEAR_SELECTED_CONVERSATION_IDS](_state) {
    _state.selectedConversationIds = [];
  },
};

export default {
  namespaced: true,
  actions,
  state,
  getters,
  mutations,
};
