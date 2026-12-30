import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { frontendURL } from 'dashboard/helper/URLHelper';
import SettingsWrapper from '../../SettingsWrapper.vue';
import ExportHistory from './ExportHistory.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/data/exports'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'settings_data_exports',
          component: ExportHistory,
          meta: {
            featureFlag: FEATURE_FLAGS.CUSTOMER_DATA_EXPORT,
            permissions: [
              'administrator',
              'agent',
              'contact_manage',
              'contact_export',
              'conversation_manage',
            ],
          },
        },
        {
          path: ':dataExportId',
          name: 'settings_data_export_show',
          component: ExportHistory,
          meta: {
            featureFlag: FEATURE_FLAGS.CUSTOMER_DATA_EXPORT,
            permissions: [
              'administrator',
              'agent',
              'contact_manage',
              'contact_export',
              'conversation_manage',
            ],
          },
        },
      ],
    },
  ],
};
