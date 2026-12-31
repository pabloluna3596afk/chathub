import { mount, flushPromises } from '@vue/test-utils';
import { createRouter, createMemoryHistory } from 'vue-router';
import { createI18n } from 'vue-i18n';
import Index from '../../calendars/Index.vue';
import Tabs from 'dashboard/components/ui/Tabs/Tabs.vue';
import TabsItem from 'dashboard/components/ui/Tabs/TabsItem.vue';
import routes from '../../calendars/calendars.routes';
import setup from 'dashboard/i18n/locale/en/appointmentsSetup.json';
import { CalendarSchedulesAPI } from 'dashboard/api/integrations/calendarBooking';

vi.mock('dashboard/composables/useAccount', async () => {
  const { ref } = await import('vue');
  return {
    useAccount: () => ({
      accountId: ref(1),
      isCloudFeatureEnabled: () => false,
      accountScopedRoute: name => ({ name }),
    }),
  };
});
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({
    getters: { 'agents/getAgents': [{ id: 8, name: 'Sam' }] },
    dispatch: vi.fn(),
  }),
}));
vi.mock('dashboard/api/integrations/calendarBooking', () => ({
  default: { setup: vi.fn(async () => ({ data: { completed: true } })) },
  CalendarResourcesAPI: {
    get: vi.fn(async () => ({ data: { payload: [] } })),
  },
  CalendarServicesAPI: {
    get: vi.fn(async () => ({ data: { payload: [] } })),
  },
  CalendarSchedulesAPI: {
    get: vi.fn(async () => ({
      data: {
        payload: [
          {
            id: 5,
            summary: 'Clinic',
            calendar_connection_id: 3,
            external_id: 'doctor',
            is_enabled: true,
            all_team_access: true,
            member_ids: [],
            ai_enabled: true,
            weekly_intervals: {},
            working_days: [1],
            hour_start: 8,
            hour_end: 18,
            closed_dates: [],
          },
        ],
        general: null,
      },
    })),
    update: vi.fn((id, data) =>
      Promise.resolve({ data: { payload: { id, ...data } } })
    ),
  },
}));
vi.mock('../useCitasPanel', async () => {
  const { ref, reactive } = await import('vue');
  return {
    useCitasPanel: () => ({
      connections: ref([{ id: 3, email: 'clinic@local.test' }]),
      calendars: ref([]),
      calendarErrors: reactive({}),
      googleConfigured: ref(true),
      loading: reactive({}),
      errors: reactive({}),
      assistants: ref([]),
      attributes: ref(null),
      templateState: ref({ functions: [], accounts: [] }),
      templateData: ref(null),
      loadConnections: vi.fn(),
      loadAttributes: vi.fn(),
      loadTemplateState: vi.fn(),
      loadAssistants: vi.fn(),
    }),
  };
});
const stubs = {
  'woot-tabs': Tabs,
  'woot-tabs-item': TabsItem,
  CalendarSettingsForm: {
    template: '<div />',
    methods: { discard() {} },
  },
  CalendarAssistantStatus: true,
  CalendarAITrial: {
    props: ['calendarId'],
    template: '<div data-testid="calendar-ai-trial">{{ calendarId }}</div>',
  },
  ListToolbar: true,
  Dialog: true,
  SettingsLayout: {
    template: '<main><slot name="header" /><slot name="body" /></main>',
  },
  BaseSettingsHeader: {
    props: ['title'],
    template: '<header>{{ title }}<slot name="actions" /></header>',
  },
  SettingsFieldSection: { template: '<section><slot /></section>' },
  TabBar: {
    props: ['tabs'],
    template:
      '<nav><button v-for="tab in tabs" :key="tab.value" @click="$emit(\'tabChanged\',tab)">{{ tab.label }}</button></nav>',
  },
  CompactTable: {
    props: ['rows'],
    template:
      '<button v-for="row in rows" :key="row.id" @click="$emit(\'rowClick\',row)">{{ row.summary }}</button>',
  },
  SaveBar: {
    props: ['hasChanges'],
    template:
      '<div v-if="hasChanges" data-save-bar><button @click="$emit(\'save\')">Save changes</button><button @click="$emit(\'discard\')">Discard</button></div>',
  },
  Checkbox: {
    props: ['modelValue'],
    template:
      '<input type="checkbox" :checked="modelValue" @change="$emit(\'update:modelValue\',$event.target.checked)" />',
  },
  CalendarScheduleEditor: {
    template: '<div />',
    methods: { discard() {} },
  },
  CalendarPeople: true,
  CalendarServices: true,
  CalendarConnectionSettings: true,
  CalendarOnboarding: true,
  CitasStepMessages: true,
  CitasStepInvitation: true,
  CitasContactData: true,
  CitasAssistantSettings: true,
  AgentSelector: true,
};
let wrapper;
afterEach(() => {
  wrapper?.unmount();
  vi.clearAllMocks();
});
const open = async (detail = false) => {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      {
        path: '/settings/calendars',
        name: 'settings_calendars',
        component: Index,
      },
      {
        path: '/settings/calendars/:calendarId',
        name: 'settings_calendar',
        component: Index,
      },
    ],
  });
  await router.push(detail ? '/settings/calendars/5' : '/settings/calendars');
  wrapper = mount(Index, {
    global: {
      plugins: [
        router,
        createI18n({
          legacy: false,
          locale: 'en',
          missingWarn: false,
          fallbackWarn: false,
          messages: { en: setup },
        }),
      ],
      stubs,
    },
  });
  await flushPromises();
  return router;
};

it('uses one list of calendars with the existing general editors', async () => {
  await open();
  expect(wrapper.text()).toContain('Clinic');
  expect(wrapper.text()).toContain('Customer messages');
  expect(wrapper.find('calendar-services-stub').exists()).toBe(true);
  expect(wrapper.find('[data-save-bar]').exists()).toBe(false);
});

it('opens the canonical calendar detail from its row', async () => {
  const router = await open();
  await wrapper
    .findAll('button')
    .find(button => button.text() === 'Clinic')
    .trigger('click');
  await flushPromises();
  expect(router.currentRoute.value.name).toBe('settings_calendar');
  expect(router.currentRoute.value.params.calendarId).toBe('5');
  expect(wrapper.text()).toContain('Collaborators');
});

it('keeps collaborator changes across tabs and saves them through one bar', async () => {
  await open(true);
  await wrapper
    .findAll('button')
    .find(button => button.text() === 'Collaborators')
    .trigger('click');
  await wrapper.find('input[type=checkbox]').setValue(false);
  await wrapper
    .findAll('button')
    .find(button => button.text() === 'Working hours')
    .trigger('click');
  expect(wrapper.find('[data-save-bar]').exists()).toBe(true);
  await wrapper
    .findAll('button')
    .find(button => button.text() === 'Save changes')
    .trigger('click');
  await flushPromises();
  expect(CalendarSchedulesAPI.update).toHaveBeenCalledWith(5, {
    all_team_access: false,
    member_ids: [],
    ai_enabled: true,
  });
  expect(wrapper.find('[data-save-bar]').exists()).toBe(false);
});

it('offers the assistant trial for this calendar only while its AI is on', async () => {
  await open(true);
  expect(wrapper.find('[data-testid="calendar-ai-trial"]').text()).toBe('5');
  CalendarSchedulesAPI.get.mockResolvedValueOnce({
    data: {
      payload: [
        {
          id: 5,
          summary: 'Clinic',
          calendar_connection_id: 3,
          external_id: 'doctor',
          is_enabled: true,
          ai_enabled: false,
          all_team_access: true,
          member_ids: [],
          weekly_intervals: {},
          working_days: [1],
          hour_start: 8,
          hour_end: 18,
          closed_dates: [],
        },
      ],
      general: null,
    },
  });
  wrapper.unmount();
  await open(true);
  expect(wrapper.find('[data-testid="calendar-ai-trial"]').exists()).toBe(
    false
  );
});

it('discards collaborator changes without sending a request', async () => {
  await open(true);
  await wrapper.find('input[type=checkbox]').setValue(false);
  await wrapper
    .findAll('button')
    .find(button => button.text() === 'Discard')
    .trigger('click');
  await flushPromises();
  expect(CalendarSchedulesAPI.update).not.toHaveBeenCalled();
  expect(wrapper.find('[data-save-bar]').exists()).toBe(false);
});

it('redirects the production URL while preserving query and hash', () => {
  const legacy = routes.routes.find(route => route.name === 'settings_citas');
  expect(
    legacy.redirect({
      params: { accountId: '7' },
      query: { message: 'reminder' },
      hash: '#hours',
    })
  ).toEqual({
    name: 'settings_calendars',
    params: { accountId: '7' },
    query: { message: 'reminder' },
    hash: '#hours',
  });
  expect(
    routes.routes[1].children.every(route =>
      route.meta.permissions.includes('administrator')
    )
  ).toBe(true);
});
