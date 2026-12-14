import { emitter } from 'shared/helpers/mitt';
import { CHATWOOT_RESET } from '../constants/appEvents';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

export default store => {
  const clear = () => store.commit('shopifyOrders/clear');
  emitter.on(CHATWOOT_RESET, clear);
  store.watch(
    (state, getters) => {
      const integration = getters['integrations/getIntegration']('shopify');
      const hook = integration.hooks?.[0];
      const accountId = state.route?.params?.accountId;
      const membership = getters.getCurrentUser.accounts.find(
        account => Number(account.id) === Number(accountId)
      );
      return JSON.stringify([
        getters.getCurrentUserID,
        state.route?.params?.accountId,
        hook?.id,
        hook?.reference_id,
        hook?.status,
        integration.enabled,
        getters['accounts/isFeatureEnabledonAccount'](
          accountId,
          FEATURE_FLAGS.SHOPIFY
        ),
        membership?.role,
        membership?.custom_role_id,
        membership?.permissions,
      ]);
    },
    clear,
    { flush: 'sync' }
  );
  store.subscribe(({ type }) => {
    if (type.startsWith('contacts/')) store.dispatch('shopifyOrders/prune');
  });
};
