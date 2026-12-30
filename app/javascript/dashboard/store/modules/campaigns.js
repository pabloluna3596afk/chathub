import * as MutationHelpers from 'shared/helpers/vuex/mutationHelpers';
import types from '../mutation-types';
import CampaignsAPI from '../../api/campaigns';
import AnalyticsHelper from '../../helper/AnalyticsHelper';
import { CAMPAIGNS_EVENTS } from '../../helper/AnalyticsHelper/events';
import { CAMPAIGN_TYPES } from 'shared/constants/campaign';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';

const campaignRequest = useAbortableRequest();

export const state = {
  records: [],
  whatsAppTotal: 0,
  sort: '-scheduled_at',
  whatsAppFilters: { statuses: [], inboxIds: [] },
  uiFlags: {
    isFetching: false,
    isCreating: false,
  },
};

export const getters = {
  getUIFlags(_state) {
    return _state.uiFlags;
  },
  getCampaigns:
    _state =>
    (campaignType, inboxChannelTypes = null) => {
      let filteredRecords = _state.records.filter(
        record => record.campaign_type === campaignType
      );

      if (inboxChannelTypes && Array.isArray(inboxChannelTypes)) {
        filteredRecords = filteredRecords.filter(record => {
          return (
            record.inbox &&
            inboxChannelTypes.includes(record.inbox.channel_type)
          );
        });
      }

      return filteredRecords.sort((a1, a2) => a1.id - a2.id);
    },
  getSMSCampaigns: (_state, _getters) => {
    const smsChannelTypes = [INBOX_TYPES.SMS, INBOX_TYPES.TWILIO];
    return _getters.getCampaigns(CAMPAIGN_TYPES.ONE_OFF, smsChannelTypes);
  },
  getWhatsAppCampaigns: _state => {
    return _state.records.filter(
      record =>
        record.campaign_type === CAMPAIGN_TYPES.ONE_OFF &&
        record.inbox?.channel_type === INBOX_TYPES.WHATSAPP
    );
  },
  getLiveChatCampaigns: (_state, _getters) => {
    const liveChatChannelTypes = [INBOX_TYPES.WEB];
    return _getters.getCampaigns(CAMPAIGN_TYPES.ONGOING, liveChatChannelTypes);
  },
  getAllCampaigns: _state => {
    return _state.records;
  },
};

export const actions = {
  get: async function getCampaigns({ commit, state: campaignState }, query) {
    commit(types.SET_CAMPAIGN_UI_FLAG, { isFetching: true });
    try {
      const { sort = campaignState.sort, ...filters } =
        typeof query === 'string' ? { sort: query } : query || {};
      const requestedSort = sort;
      const response = await campaignRequest.run(signal =>
        CampaignsAPI.get(requestedSort, { signal, ...filters })
      );
      if (!response) return;
      commit(
        'setWhatsAppTotal',
        Number(response.headers['x-whatsapp-total-count'])
      );
      commit('setSort', requestedSort);
      commit(types.SET_CAMPAIGNS, response.data);
    } catch (error) {
      // Ignore error
    } finally {
      commit(types.SET_CAMPAIGN_UI_FLAG, {
        isFetching: campaignRequest.isPending.value,
      });
    }
  },
  create: async function createCampaign({ commit }, campaignObj) {
    commit(types.SET_CAMPAIGN_UI_FLAG, { isCreating: true });
    try {
      const response = await CampaignsAPI.create(campaignObj);
      commit(types.ADD_CAMPAIGN, response.data);
    } catch (error) {
      throw new Error(error);
    } finally {
      commit(types.SET_CAMPAIGN_UI_FLAG, { isCreating: false });
    }
  },
  update: async ({ commit }, { id, ...updateObj }) => {
    commit(types.SET_CAMPAIGN_UI_FLAG, { isUpdating: true });
    try {
      const response = await CampaignsAPI.update(id, updateObj);
      AnalyticsHelper.track(CAMPAIGNS_EVENTS.UPDATE_CAMPAIGN);
      commit(types.EDIT_CAMPAIGN, response.data);
    } catch (error) {
      throw new Error(error);
    } finally {
      commit(types.SET_CAMPAIGN_UI_FLAG, { isUpdating: false });
    }
  },
  delete: async ({ commit }, id) => {
    commit(types.SET_CAMPAIGN_UI_FLAG, { isDeleting: true });
    try {
      await CampaignsAPI.delete(id);
      AnalyticsHelper.track(CAMPAIGNS_EVENTS.DELETE_CAMPAIGN);
      commit(types.DELETE_CAMPAIGN, id);
    } catch (error) {
      throw new Error(error);
    } finally {
      commit(types.SET_CAMPAIGN_UI_FLAG, { isDeleting: false });
    }
  },
};

export const mutations = {
  setWhatsAppTotal(_state, total) {
    _state.whatsAppTotal = total;
  },
  setWhatsAppFilters(_state, filters) {
    _state.whatsAppFilters = filters;
  },
  setSort(_state, sort) {
    _state.sort = sort;
  },
  [types.SET_CAMPAIGN_UI_FLAG](_state, data) {
    _state.uiFlags = {
      ..._state.uiFlags,
      ...data,
    };
  },

  [types.ADD_CAMPAIGN]: MutationHelpers.create,
  [types.SET_CAMPAIGNS]: MutationHelpers.set,
  [types.EDIT_CAMPAIGN]: MutationHelpers.update,
  [types.DELETE_CAMPAIGN](_state, id) {
    if (
      _state.records.some(
        record =>
          record.id === id &&
          record.campaign_type === CAMPAIGN_TYPES.ONE_OFF &&
          record.inbox?.channel_type === INBOX_TYPES.WHATSAPP
      )
    ) {
      _state.whatsAppTotal -= 1;
    }
    MutationHelpers.destroy(_state, id);
  },
};

export default {
  namespaced: true,
  actions,
  state,
  getters,
  mutations,
};
