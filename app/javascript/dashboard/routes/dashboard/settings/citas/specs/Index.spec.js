import { flushPromises, mount } from '@vue/test-utils';
import { createRouter, createMemoryHistory, RouterView } from 'vue-router';
import { createI18n } from 'vue-i18n';
import { ref } from 'vue';
import Index from '../Index.vue';
import AssistantAPI from 'dashboard/api/captain/assistant';
import CalendarBooking, {
  CalendarResourcesAPI,
  CalendarServicesAPI,
  CalendarSchedulesAPI,
} from 'dashboard/api/integrations/calendarBooking';
import en from 'dashboard/i18n/locale/en/calendarActivationKit.json';
import es from 'dashboard/i18n/locale/es/calendarActivationKit.json';
import setupEn from 'dashboard/i18n/locale/en/appointmentsSetup.json';
import setupEs from 'dashboard/i18n/locale/es/appointmentsSetup.json';

const captainEnabled = ref(false);
const mocks = vi.hoisted(() => ({ admin: { value: true }, dispatch: vi.fn() }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountId: ref(7),
    isCloudFeatureEnabled: () => captainEnabled.value,
    accountScopedRoute: name => ({ name }),
  }),
}));
vi.mock('dashboard/composables/useAdmin', async () => {
  const { computed } = await import('vue');
  return { useAdmin: () => ({ isAdmin: computed(() => mocks.admin.value) }) };
});
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
}));
vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  default: { setup: vi.fn() },
  CalendarResourcesAPI: { get: vi.fn() },
  CalendarServicesAPI: { get: vi.fn() },
  CalendarSchedulesAPI: { get: vi.fn() },
}));
vi.mock('dashboard/api/integrations/calendar', () => ({
  default: {
    getCalendars: vi.fn().mockResolvedValue({ data: { payload: [] } }),
    getTemplateDrafts: vi.fn().mockResolvedValue({ data: { results: {} } }),
    getAppointmentAttributes: vi.fn().mockResolvedValue({ data: {} }),
  },
}));
vi.mock('dashboard/api/captain/assistant', () => ({
  default: { get: vi.fn() },
}));

const section = {
  props: ['title', 'description', 'expanded'],
  template:
    '<section :data-expanded="expanded"><h2>{{ title }}</h2><p>{{ description }}</p><slot name="actions" /><slot v-if="expanded" /></section>',
};
const messages = {
  props: ['expanded'],
  template:
    '<section data-testid="messages-step" :data-expanded="expanded"><slot v-if="expanded" /></section>',
};
const wrappers = [];
afterEach(() => wrappers.splice(0).forEach(wrapper => wrapper.unmount()));
const mountPage = async query => {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/', component: Index },
      {
        path: '/calendars',
        name: 'calendars_dashboard_index',
        component: { template: '<div />' },
      },
    ],
  });
  await router.push({ path: '/', query });
  const i18n = createI18n({
    legacy: false,
    locale: 'en',
    fallbackLocale: 'en',
    missingWarn: false,
    fallbackWarn: false,
    messages: { en: { ...en, ...setupEn }, es: { ...es, ...setupEs } },
  });
  const wrapper = mount(RouterView, {
    global: {
      plugins: [router, i18n],
      stubs: {
        SettingsLayout: {
          template: '<main><slot name="header" /><slot name="body" /></main>',
        },
        BaseSettingsHeader: {
          props: ['description'],
          template:
            '<header><p data-testid="description">{{ description }}</p><slot name="actions" /></header>',
        },
        CitasSettingsSection: section,
        CitasStepMessages: messages,
        CitasStepInvitation: {
          props: ['expanded'],
          template:
            '<div data-testid="invitation-step" :data-expanded="expanded" />',
        },
        CitasContactData: true,
        CalendarConnectionSettings: true,
        CalendarPeople: true,
        CalendarServices: true,
        CalendarScheduleEditor: true,
        CalendarOnboarding: true,
        CitasAssistantSettings: true,
        UnsavedChangesGuard: true,
        Button: true,
      },
    },
  });
  await flushPromises();
  wrappers.push(wrapper);
  return { wrapper, router, i18n };
};

describe('Appointment settings', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    captainEnabled.value = false;
    AssistantAPI.get.mockResolvedValue({ data: { payload: [] } });
    mocks.admin.value = true;
    mocks.dispatch.mockResolvedValue({ payload: [] });
    CalendarBooking.setup.mockResolvedValue({ data: { completed: true } });
    [CalendarResourcesAPI, CalendarServicesAPI, CalendarSchedulesAPI].forEach(
      api => api.get.mockResolvedValue({ data: { payload: [] } })
    );
  });
  it.each([
    ['calendarios', 'citas-connection-step'],
    ['mensajes', 'messages-step'],
    ['invitacion', 'invitation-step'],
  ])(
    'keeps the legacy %s link working and clears its query',
    async (tab, id) => {
      const { wrapper, router } = await mountPage({ tab });
      expect(router.currentRoute.value.query.tab).toBeUndefined();
      expect(
        wrapper.get(`[data-testid="${id}"]`).attributes('data-expanded')
      ).toBe('true');
    }
  );
  it('provides six primary sections and keeps save actions hidden without edits', async () => {
    const { wrapper } = await mountPage({});
    expect(
      wrapper.findAll(
        '[data-testid^="citas-"][data-testid$="-step"], [data-testid="messages-step"]'
      )
    ).toHaveLength(6);
    expect(wrapper.find('header button-stub').exists()).toBe(false);
    expect(wrapper.text()).not.toContain('APPOINTMENTS_SETUP.');
  });
  it('loads assistants when the account feature arrives after the settings page mounts', async () => {
    const { wrapper } = await mountPage({});
    expect(AssistantAPI.get).not.toHaveBeenCalled();
    captainEnabled.value = true;
    await flushPromises();
    expect(AssistantAPI.get).toHaveBeenCalledOnce();
    wrapper.unmount();
  });

  it('does not request administrative configuration for a non-administrator', async () => {
    mocks.admin.value = false;
    await mountPage({});
    expect(CalendarResourcesAPI.get).not.toHaveBeenCalled();
    expect(CalendarBooking.setup).not.toHaveBeenCalled();
  });
  it('keeps a configuration error visible instead of hiding it as an empty result', async () => {
    CalendarServicesAPI.get.mockRejectedValueOnce(new Error('offline'));
    const { wrapper } = await mountPage({});
    expect(wrapper.get('[role="alert"]').text()).toContain('Could not load');
  });
  it('updates the description when the language changes', async () => {
    const { wrapper, i18n } = await mountPage({});
    expect(wrapper.get('[data-testid="description"]').text()).toBe(
      en.CITAS_SCREEN.DESCRIPTION
    );
    i18n.global.locale.value = 'es';
    await flushPromises();
    expect(wrapper.get('[data-testid="description"]').text()).toBe(
      es.CITAS_SCREEN.DESCRIPTION
    );
  });
  it('provides matching English and Spanish setup keys', () => {
    expect(Object.keys(setupEn.APPOINTMENTS_SETUP).sort()).toEqual(
      Object.keys(setupEs.APPOINTMENTS_SETUP).sort()
    );
  });
});
