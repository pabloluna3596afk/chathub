import { emitter } from 'shared/helpers/mitt';
import { CHATWOOT_RESET } from '../constants/appEvents';

export default store => {
  const clear = () => store.commit('shopifyOrders/clear');
  emitter.on(CHATWOOT_RESET, clear);
  store.watch(
    (state, getters) => {
      const integration = getters['integrations/getIntegration']('shopify');
      const hook = integration.hooks?.[0];
      return JSON.stringify([
        getters.getCurrentUserID,
        state.route?.params?.accountId,
        hook?.id,
        hook?.reference_id,
        hook?.status,
        integration.enabled,
      ]);
    },
    clear,
    { flush: 'sync' }
  );
  store.subscribe(({ type }) => {
    if (type.startsWith('contacts/')) store.dispatch('shopifyOrders/prune');
  });
};
