import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { frontendURL } from 'dashboard/helper/URLHelper';
import SettingsWrapper from '../SettingsWrapper.vue';
import SettingsContent from '../Wrapper.vue';
import Index from './Index.vue';
const meta = {
  reuseOnQueryChange: true,
  featureFlag: FEATURE_FLAGS.CALENDAR,
  permissions: ['administrator'],
};
export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/citas'),
      name: 'settings_citas',
      redirect: to => ({
        name: 'settings_calendars',
        params: { accountId: to.params.accountId },
        query: to.query,
        hash: to.hash,
      }),
    },
    {
      path: frontendURL('accounts/:accountId/settings/calendars'),
      component: SettingsWrapper,
      props: { keepAlive: false },
      children: [
        { path: '', name: 'settings_calendars', component: Index, meta },
      ],
    },
    {
      path: frontendURL('accounts/:accountId/settings/calendars'),
      component: SettingsContent,
      props: to => ({
        headerTitle: 'CALENDAR_SETTINGS.TITLE',
        showBackButton: true,
        backUrl: {
          name: 'settings_calendars',
          params: { accountId: to.params.accountId },
        },
        fullWidth: true,
        keepAlive: false,
      }),
      children: [
        {
          path: ':calendarId',
          name: 'settings_calendar',
          component: Index,
          meta,
        },
      ],
    },
  ],
};
