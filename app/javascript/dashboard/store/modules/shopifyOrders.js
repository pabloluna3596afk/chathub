/* eslint no-param-reassign: 0 */
import ShopifyAPI from '../../api/integrations/shopify';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

export const CACHE_TTL = 60 * 1000;
export const cacheKey = ({ accountId, contactId, shop }) =>
  JSON.stringify([String(accountId), String(contactId), shop]);
export const contactIdentity = contact =>
  JSON.stringify([
    contact?.email,
    contact?.phone_number,
    contact?.additional_attributes?.shopify_customer?.id,
  ]);

export const getters = {
  getOrders: (state, _, __, rootGetters) => context => {
    const entry = state.records[cacheKey(context)];
    return entry &&
      rootGetters['accounts/isFeatureEnabledonAccount'](
        context.accountId,
        FEATURE_FLAGS.SHOPIFY
      ) &&
      entry.conversationId === context.conversationId &&
      entry.identity === context.identity &&
      Date.now() - entry.fetchedAt < CACHE_TTL
      ? entry
      : null;
  },
};

export const mutations = {
  start(state, { key, requestId }) {
    state.sequence = requestId;
    state.requests[key] = requestId;
  },
  set(state, { key, entry }) {
    state.records[key] = entry;
  },
  remove(state, key) {
    delete state.records[key];
    delete state.requests[key];
  },
  clear(state) {
    state.records = {};
    state.requests = {};
  },
};

export const actions = {
  prune({ state, commit, rootGetters }) {
    Object.entries(state.records).forEach(([key, entry]) => {
      const contact = rootGetters['contacts/getContact'](entry.contactId);
      if (
        Date.now() - entry.fetchedAt >= CACHE_TTL ||
        contactIdentity(contact) !== entry.identity
      ) {
        commit('remove', key);
      }
    });
  },
  async get(
    { state, commit, dispatch, rootGetters },
    { context, customerId, signal }
  ) {
    if (
      !rootGetters['accounts/isFeatureEnabledonAccount'](
        context.accountId,
        FEATURE_FLAGS.SHOPIFY
      )
    ) {
      commit('clear');
      return { error: true, customers: [] };
    }
    dispatch('prune');
    const key = cacheKey(context);
    if (customerId !== undefined) commit('remove', key);
    const requestId = state.sequence + 1;
    commit('start', { key, requestId });
    const isCurrent = () =>
      !signal.aborted && state.requests[key] === requestId;
    try {
      const { data } = await ShopifyAPI.getOrders(context.contactId, {
        conversationId: context.conversationId,
        customerId,
        signal,
      });
      if (!isCurrent()) return undefined;
      commit('set', {
        key,
        entry: {
          ...context,
          orders: data.orders,
          customerId: data.customer_id,
          fetchedAt: Date.now(),
        },
      });
      return { success: true };
    } catch (error) {
      if (!isCurrent()) return undefined;
      const status = error.response?.status;
      const customers = error.response?.data?.customers || [];
      if ([401, 403, 404].includes(status)) commit('clear');
      else if (customers.length) commit('remove', key);
      return { error: true, customers };
    }
  },
};

export default {
  namespaced: true,
  state: () => ({ records: {}, requests: {}, sequence: 0 }),
  getters,
  mutations,
  actions,
};
