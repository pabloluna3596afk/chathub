import { FEATURE_FLAGS } from '../../../../featureFlags';
import { frontendURL } from '../../../../helper/URLHelper';
import SettingsWrapper from '../SettingsWrapper.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/sales-pipeline'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'settings_sales_pipeline',
          component: () => import('./Index.vue'),
          meta: {
            featureFlag: FEATURE_FLAGS.SALES_PIPELINE,
            permissions: ['administrator'],
          },
        },
      ],
    },
  ],
};
