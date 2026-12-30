import {
  mount,
  shallowMount,
  flushPromises,
  enableAutoUnmount,
  config,
} from '@vue/test-utils';
import { reactive, nextTick } from 'vue';
import { createRouter, createMemoryHistory } from 'vue-router';
import { createI18n } from 'vue-i18n';
import { routeIsAccessibleFor } from 'dashboard/helper/routeHelpers';
import routes from '../assignmentPolicy.routes';
import Index from '../Index.vue';
import Sidebar from 'dashboard/components-next/sidebar/Sidebar.vue';
import SidebarGroup from 'dashboard/components-next/sidebar/SidebarGroup.vue';
import ContactOwnerPage from '../pages/ContactOwnerPage.vue';
import ContactOwnerSettings from '../components/ContactOwnerSettings.vue';
import esSettings from 'dashboard/i18n/locale/es/settings.json';
import esContact from 'dashboard/i18n/locale/es/contact.json';

const { store } = vi.hoisted(() => ({
  store: { getters: {}, dispatch: vi.fn() },
}));
vi.mock('../pages/AgentAssignmentIndexPage.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('../pages/AgentAssignmentCreatePage.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('../pages/AgentAssignmentEditPage.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('../pages/AgentCapacityIndexPage.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('../pages/AgentCapacityCreatePage.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('../pages/AgentCapacityEditPage.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('dashboard/components/widgets/BackButton.vue', () => ({
  default: { template: '<button />' },
}));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));
vi.mock(
  'dashboard/components-next/NewConversation/ComposeConversation.vue',
  () => ({ default: { template: '<div />' } })
);
vi.mock('dashboard/store', () => ({ default: store }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
enableAutoUnmount(afterEach);
const originalPlugins = config.global.plugins;
config.global.plugins = [
  createI18n({
    legacy: false,
    locale: 'es',
    messages: { es: { ...esSettings, ...esContact } },
    missingWarn: false,
    fallbackWarn: false,
  }),
  ...originalPlugins.slice(1),
];
afterAll(() => {
  config.global.plugins = originalPlugins;
});
let records;
let router;

beforeEach(() => {
  records = reactive({
    1: {
      id: 1,
      contact_owner_available: true,
      settings: { contact_owner_enabled: false },
      features: {},
    },
    2: { id: 2, contact_owner_available: false, settings: {}, features: {} },
  });
  store.getters = reactive({
    getCurrentRole: 'administrator',
    getCurrentAccountId: 1,
    getCurrentUserID: 7,
    getCurrentUser: {
      id: 7,
      accounts: [{ id: 1, permissions: ['administrator'] }],
    },
    getUISettings: {},
    'calendarConnections/hasGoogleConnection': () => false,
    'inboxes/getInboxes': [],
    'labels/getLabelsOnSidebar': [],
    'teams/getMyTeams': [],
    'internalTasks/getMyOpenTaskCount': 0,
    'internalTasks/getMyTaskAttention': {
      overdue: 0,
      urgent: 0,
      next_due_at: null,
    },
    'customViews/getContactCustomViews': [],
    'customViews/getConversationCustomViews': [],
    'sidebarSortPreferences/getSectionSort': () => 'alphabetical',
    'globalConfig/isACustomBrandedInstance': false,
    'accounts/getAccount': id => records[id] || {},
    'accounts/isFeatureEnabledonAccount': (id, flag) =>
      records[id]?.features?.[flag] === true,
  });
  store.dispatch.mockImplementation(
    async (action, { accountId } = {}) => records[accountId]
  );
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      ...routes.routes,
      {
        path: '/app/accounts/:accountId/dashboard',
        name: 'home',
        component: { template: '<div>Home</div>' },
      },
    ],
  });
});
const render = component =>
  mount(component, {
    global: {
      plugins: [
        app => {
          app.config.globalProperties.$store = store;
        },
        router,
      ],
      mocks: { $store: store },
      stubs: { WootLoadingState: true },
    },
  });

describe('contact owner navigation', () => {
  it('opens the real owner route and mounted master-off form without assignment flags', async () => {
    await router.push(
      '/app/accounts/1/settings/assignment-policy/contact-owner'
    );
    expect(router.currentRoute.value.name).toBe('contact_owner_settings');
    const wrapper = render(ContactOwnerPage);
    await flushPromises();
    expect(wrapper.findComponent(ContactOwnerSettings).exists()).toBe(true);
    expect(wrapper.text()).toContain('Responsable del contacto');
    expect(wrapper.find('form').exists()).toBe(true);
  });

  it('loads account availability before deciding a fresh direct navigation', async () => {
    records[1] = { id: 1, features: {} };
    store.dispatch.mockImplementationOnce(async () => {
      records[1] = {
        id: 1,
        contact_owner_available: true,
        features: {},
        settings: {},
      };
      return records[1];
    });
    await router.push(
      '/app/accounts/1/settings/assignment-policy/contact-owner'
    );
    expect(store.dispatch).toHaveBeenCalledWith('accounts/get', {
      accountId: '1',
    });
    expect(router.currentRoute.value.name).toBe('contact_owner_settings');
  });

  it('refuses a lower-plan direct URL', async () => {
    await router.push(
      '/app/accounts/2/settings/assignment-policy/contact-owner'
    );
    expect(router.currentRoute.value.name).toBe('home');
  });

  it('removes the form and leaves the mounted page after downgrade', async () => {
    await router.push(
      '/app/accounts/1/settings/assignment-policy/contact-owner'
    );
    const wrapper = render(ContactOwnerPage);
    await flushPromises();
    records[1].contact_owner_available = false;
    await flushPromises();
    expect(wrapper.find('form').exists()).toBe(false);
    expect(router.currentRoute.value.name).toBe('home');
  });

  it('hides the previous form while an account switch loads and refuses the lower plan', async () => {
    await router.push(
      '/app/accounts/1/settings/assignment-policy/contact-owner'
    );
    const wrapper = render(ContactOwnerPage);
    await flushPromises();
    let finish;
    store.dispatch.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          finish = resolve;
        })
    );
    await router.push(
      '/app/accounts/2/settings/assignment-policy/contact-owner'
    );
    await nextTick();
    expect(wrapper.find('form').exists()).toBe(false);
    finish(records[2]);
    await flushPromises();
    expect(router.currentRoute.value.name).toBe('home');
    await router.push(
      '/app/accounts/1/settings/assignment-policy/contact-owner'
    );
    await flushPromises();
    expect(wrapper.find('form').exists()).toBe(true);
    expect(wrapper.findAll('input[type=radio]')).toHaveLength(0);
  });

  it('fails closed when refreshed account details cannot be loaded', async () => {
    await router.push(
      '/app/accounts/1/settings/assignment-policy/contact-owner'
    );
    store.dispatch.mockResolvedValueOnce(null);
    const wrapper = render(ContactOwnerPage);
    await flushPromises();
    expect(wrapper.find('form').exists()).toBe(false);
    expect(router.currentRoute.value.name).toBe('home');
  });

  it('shows only the owner card in the centre when V2 and advanced are disabled', async () => {
    await router.push('/app/accounts/1/settings/assignment-policy/index');
    const wrapper = render(Index);
    expect(wrapper.text()).toContain('Responsable del contacto');
    expect(wrapper.findAllComponents({ name: 'AssignmentCard' })).toHaveLength(
      1
    );
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(router.currentRoute.value.name).toBe('contact_owner_settings');
  });

  it('hides owner cards on lower plans while retaining assignment and capacity cards and Spanish copy', async () => {
    records[2].features = { assignment_v2: true, advanced_assignment: true };
    await router.push('/app/accounts/2/settings/assignment-policy/index');
    const wrapper = render(Index);
    expect(wrapper.text()).not.toContain('Responsable del contacto');
    expect(wrapper.findAllComponents({ name: 'AssignmentCard' })).toHaveLength(
      2
    );
    expect(wrapper.text()).toContain('Distribuye las conversaciones por igual');
    expect(wrapper.text()).toContain('Añade reglas de reparto equitativo');
    expect(wrapper.text()).toContain('Añade bandejas a una política');
    expect(wrapper.text()).toContain('Define el máximo de conversaciones');
    expect(wrapper.text()).toContain('Crea excepciones según las etiquetas');
    expect(wrapper.text()).toContain('Añade agentes a una política');
  });

  it('keeps the mounted sidebar entry available with the master and assignment flags off', async () => {
    await router.push('/app/accounts/1/settings/assignment-policy/index');
    const wrapper = shallowMount(Sidebar, {
      global: {
        plugins: [
          app => {
            app.config.globalProperties.$store = store;
          },
          router,
        ],
        provide: { store },
        stubs: {
          SidebarGroup: { props: ['name', 'children'], template: '<div />' },
        },
      },
    });
    const settings = wrapper
      .findAllComponents(SidebarGroup)
      .find(group => group.props('name') === 'Settings');
    const assignmentEntry = () =>
      settings
        .props('children')
        .flatMap(item => item.children || item)
        .find(item => item.name === 'Settings Agent Assignment');
    expect(assignmentEntry()).toMatchObject({
      to: { name: 'assignment_policy_index' },
      activeOn: expect.arrayContaining(['contact_owner_settings']),
    });
    records[1].contact_owner_available = false;
    await nextTick();
    expect(assignmentEntry()).toBeUndefined();
    records[1].features.advanced_assignment = true;
    await nextTick();
    expect(assignmentEntry()).toBeDefined();
  });

  it('retains the existing route permissions and capability metadata', () => {
    const children = routes.routes[0].children;
    const owner = children.find(
      route => route.name === 'contact_owner_settings'
    );
    expect(routeIsAccessibleFor(owner, ['agent'])).toBe(false);
    expect(routeIsAccessibleFor(owner, ['administrator'])).toBe(true);
    expect(owner.meta.featureFlag).toBeUndefined();
    children
      .filter(route => route.name?.startsWith('agent_assignment_'))
      .forEach(route => {
        expect(route.meta.featureFlag).toBe('assignment_v2');
        expect(route.meta.permissions).toEqual(['administrator']);
      });
    children
      .filter(route => route.name?.startsWith('agent_capacity_'))
      .forEach(route => {
        expect(route.meta.featureFlag).toBe('advanced_assignment');
        expect(route.meta.permissions).toEqual(['administrator']);
      });
  });
});

it('MENU-05 excludes a closed mobile sidebar from focus while keeping desktop interactive', async () => {
  const originalWidth = window.innerWidth;
  Object.defineProperty(window, 'innerWidth', {
    configurable: true,
    writable: true,
    value: 390,
  });
  await router.push('/app/accounts/1/settings/assignment-policy/contact-owner');
  const wrapper = mount(Sidebar, {
    global: {
      plugins: [
        app => {
          app.config.globalProperties.$store = store;
          app.provide('store', store);
        },
        router,
      ],
      mocks: { $store: store },
      stubs: {
        SidebarAccountSwitcher: { template: '<button>Organization</button>' },
        SidebarProfileMenu: { template: '<button>Agent</button>' },
        SidebarGroup: { props: ['children'], template: '<li/>' },
        ActivityButton: true,
        SidebarChangelogCard: true,
        SidebarChangelogButton: true,
        ComposeConversation: true,
        RouterLink: true,
      },
    },
  });
  try {
    await flushPromises();
    expect(wrapper.get('aside').attributes('inert')).toBeDefined();
    await wrapper.setProps({ isMobileSidebarOpen: true });
    expect(wrapper.get('aside').attributes('inert')).toBeUndefined();
    await wrapper.setProps({ isMobileSidebarOpen: false });
    window.innerWidth = 1280;
    window.dispatchEvent(new Event('resize'));
    await flushPromises();
    expect(wrapper.get('aside').attributes('inert')).toBeUndefined();
  } finally {
    wrapper.unmount();
    window.innerWidth = originalWidth;
    window.dispatchEvent(new Event('resize'));
  }
});

it('MENU-07 waits for assignment features even when owner availability is already present', async () => {
  records[1] = { id: 1, contact_owner_available: false, settings: {} };
  store.dispatch.mockImplementationOnce(async () => {
    records[1].features = { assignment_v2: true };
    return records[1];
  });
  await router.push('/app/accounts/1/settings/assignment-policy/index');
  expect(store.dispatch).toHaveBeenCalledWith('accounts/get', {
    accountId: '1',
  });
  expect(router.currentRoute.value.name).toBe('assignment_policy_index');
});

it('AV-02 keeps the drawer open for its floating status panel and removes panels when the drawer closes', async () => {
  const originalWidth = window.innerWidth;
  window.innerWidth = 390;
  store.getters.getCurrentUserAvailability = 'online';
  store.getters.getCurrentUserAutoOffline = false;
  store.getters['globalConfig/get'] = {};
  store.getters.getCurrentUser.available_name = 'Agent';
  await router.push('/app/accounts/1/settings/assignment-policy/contact-owner');
  const wrapper = mount(Sidebar, {
    attachTo: document.body,
    props: { isMobileSidebarOpen: true },
    global: {
      plugins: [
        app => {
          app.config.globalProperties.$store = store;
          app.provide('store', store);
        },
        router,
      ],
      mocks: { $store: store },
      stubs: {
        SidebarAccountSwitcher: true,
        SidebarGroup: { props: ['children'], template: '<li />' },
        ActivityButton: true,
        SidebarChangelogCard: true,
        SidebarChangelogButton: true,
        ComposeConversation: true,
        RouterLink: true,
      },
    },
  });
  try {
    await flushPromises();
    await wrapper.get('button[aria-label="Agent"]').trigger('click');
    await wrapper
      .get('.n-dropdown-body [aria-haspopup="menu"]')
      .trigger('click');
    await flushPromises();
    await new Promise(resolve => {
      setTimeout(resolve, 0);
    });
    const panel = document.querySelector('[data-menu-popover]');
    expect(panel).not.toBeNull();
    panel.dispatchEvent(new MouseEvent('pointerdown', { bubbles: true }));
    panel.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    await flushPromises();
    expect(wrapper.emitted('closeMobileSidebar')).toBeUndefined();
    await new Promise(resolve => {
      setTimeout(resolve, 0);
    });
    const outside = document.createElement('button');
    document.body.append(outside);
    outside.dispatchEvent(
      new MouseEvent('pointerdown', { bubbles: true, composed: true })
    );
    outside.dispatchEvent(
      new MouseEvent('click', { bubbles: true, composed: true, detail: 1 })
    );
    outside.remove();
    await flushPromises();
    expect(wrapper.emitted('closeMobileSidebar')).toHaveLength(1);
    await wrapper.setProps({ isMobileSidebarOpen: false });
    expect(document.querySelector('[data-menu-popover]')).toBeNull();
    expect(document.querySelector('.n-dropdown-body')).toBeNull();
  } finally {
    wrapper.unmount();
    window.innerWidth = originalWidth;
    window.dispatchEvent(new Event('resize'));
  }
});
