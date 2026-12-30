import { shallowMount, flushPromises } from '@vue/test-utils';
import AgentBots from '../agentBots/Index.vue';
import CustomRoles from '../customRoles/Index.vue';
import Flows from '../flows/Index.vue';
import BusinessRules from '../businessRules/Index.vue';
import AuditLogs from '../auditlogs/Index.vue';
import MultipleIntegrationHooks from '../integrations/MultipleIntegrationHooks.vue';
import WebhooksTable from '../integrations/Webhooks/WebhooksTable.vue';
import DashboardAppsTable from '../integrations/DashboardApps/DashboardAppsTable.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import ListNoResults from 'dashboard/components-next/list-toolbar/ListNoResults.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';

const state = vi.hoisted(() => ({
  locale: 'es',
  getters: {},
  account: {},
  integration: {},
  inboxHook: false,
  dispatch: vi.fn().mockResolvedValue(),
  updateAccount: vi.fn().mockResolvedValue(),
  push: vi.fn(),
}));
vi.mock('vue-i18n', async () => {
  const { computed } = await import('vue');
  return {
    useI18n: () => ({ t: key => key, locale: computed(() => state.locale) }),
  };
});
vi.mock('vue-router', () => ({
  useRoute: () => ({ name: 'auditlogs_list', query: {} }),
  useRouter: () => ({ push: state.push }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  return {
    useStore: () => ({ dispatch: state.dispatch }),
    useMapGetter: key => computed(() => state.getters[key]),
    useStoreGetters: () =>
      new Proxy({}, { get: (_, key) => computed(() => state.getters[key]) }),
  };
});
vi.mock('dashboard/composables/useAccount', async () => {
  const { ref } = await import('vue');
  return {
    useAccount: () => ({
      currentAccount: ref(state.account),
      updateAccount: state.updateAccount,
    }),
  };
});
vi.mock('dashboard/composables/useIntegrationHook', async () => {
  const { ref } = await import('vue');
  return {
    useIntegrationHook: () => ({
      integration: ref(state.integration),
      isHookTypeInbox: ref(state.inboxHook),
      hasConnectedHooks: ref(true),
    }),
  };
});
const global = {
  mocks: { $t: key => key },
  stubs: {
    ListTable: false,
    SettingsLayout: {
      template: '<div><slot name="header"/><slot name="body"/><slot/></div>',
    },
    BaseSettingsHeader: {
      name: 'BaseSettingsHeader',
      emits: ['update:searchQuery'],
      template: '<div />',
    },
    WootModal: { template: '<div><slot/></div>' },
    WootDeleteModal: {
      name: 'WootDeleteModal',
      props: ['show', 'onConfirm'],
      template: '<button @click="onConfirm" />',
    },
    Dialog: {
      name: 'Dialog',
      props: ['type'],
      template: '<div />',
      methods: { open: vi.fn(), close: vi.fn() },
    },
  },
};
beforeEach(() => {
  sessionStorage.clear();
  state.dispatch.mockClear();
  state.updateAccount.mockClear();
  state.push.mockClear();
  state.getters = {
    'agentBots/getBots': [
      { id: 1, name: 'System', system_bot: true },
      {
        id: 2,
        name: 'Demo connector',
        description: 'Webhook',
        outgoing_url: 'https://example.com/bot',
      },
    ],
    'agentBots/getUIFlags': {},
    'customRole/getCustomRoles': [
      {
        id: 1,
        name: 'Supervisor',
        description: 'Demo role',
        permissions: ['conversation_manage'],
      },
    ],
    'customRole/getUIFlags': {},
    'accounts/isFeatureEnabledonAccount': () => true,
    getCurrentAccountId: 1,
    'flows/getFlows': [
      { id: 1, name: 'Demo flow', category: 'Support', active: true },
    ],
    'flows/getUIFlags': {},
    'auditlogs/getAuditLogs': [
      {
        id: 1,
        created_at: 1730000000,
        location: 'Demo location',
        remote_address: '192.0.2.1',
      },
    ],
    'auditlogs/getUIFlags': {},
    'auditlogs/getMeta': { currentPage: 2, totalEntries: 30, perPage: 15 },
    'agents/getAgents': [],
    'globalConfig/get': { installationName: 'ChatHub' },
  };
  state.account = {
    settings: {
      business_rules: [
        {
          id: 'demo',
          name: 'Demo rule',
          type: 'require_assignee_on_status',
          enabled: true,
          config: { status: 'resolved' },
        },
      ],
    },
  };
  state.integration = {
    id: 'demo',
    name: 'Demo',
    visible_properties: ['channel_name'],
    hooks: [
      {
        id: 1,
        settings: { channel_name: 'Demo channel', secret: 'never-render' },
        inbox: { name: 'Demo inbox' },
      },
    ],
  };
  state.inboxHook = true;
});

it('retains connector system restrictions and name search', async () => {
  const wrapper = shallowMount(AgentBots, { global });
  const table = wrapper.getComponent(CompactTable);
  expect(table.props('rowActions')(table.props('rows')[0])).toEqual([]);
  expect(
    table
      .props('rowActions')(table.props('rows')[1])
      .map(action => action.action)
  ).toEqual(['edit', 'delete']);
  expect(
    table
      .props('columns')
      .find(column => column.key === 'url')
      .value(table.props('rows')[1])
  ).toBe('https://example.com/bot');
  await wrapper
    .getComponent(ListToolbar)
    .vm.$emit('update:searchQuery', 'connector');
  expect(table.props('rows')).toHaveLength(1);
  wrapper.unmount();
});
it.each(['cell-download', 'trailing'])(
  'retains role contact permissions and requires confirmation to delete (%s)',
  async actionSlot => {
    state.getters['customRole/getCustomRoles'][0].permissions = [
      'conversation_manage',
      'contact_view_inbox',
      'contact_export',
    ];
    state.getters['agents/getAgents'] = [
      { id: 1, role: 'administrator', custom_role_id: 1 },
      { id: 2, role: 'agent' },
      { id: 3, role: 'agent', custom_role_id: 1 },
      { id: 4, role: 'agent', custom_role_id: 1 },
      { id: 5, role: 'agent', custom_role_id: 2 },
    ];
    const wrapper = shallowMount(CustomRoles, {
      global: {
        ...global,
        stubs: {
          ...global.stubs,
          ListTable: {
            props: ['columns', 'rows'],
            template: `<div><div v-for="row in rows" :key="row.id" :data-role-id="row.id"><slot name="${actionSlot}" :row="row" /></div></div>`,
          },
        },
      },
    });
    const table = wrapper.getComponent(ListTable);
    const columns = table.props('columns');
    expect(columns.map(({ key, label }) => ({ key, label }))).toEqual([
      { key: 'name', label: 'CUSTOM_ROLE.LIST.TABLE_HEADER.NAME' },
      { key: 'people', label: 'CUSTOM_ROLE.LIST.TABLE_HEADER.PEOPLE' },
      { key: 'visibility', label: 'CUSTOM_ROLE.CONTACT_ACCESS.COLUMN' },
      { key: 'download', label: 'CUSTOM_ROLE.CONTACT_ACCESS.EXPORT' },
    ]);
    const row = table.props('rows').find(role => role.id === 1);
    expect(
      columns.map(column =>
        column.value ? column.value(row) : row[column.key]
      )
    ).toEqual([
      'Supervisor',
      2,
      'CUSTOM_ROLE.CONTACT_ACCESS.INBOX',
      'CUSTOM_ROLE.CONTACT_ACCESS.YES',
    ]);
    expect(
      table
        .get('[data-role-id="administrator"]')
        .findComponent(MenuPopover)
        .exists()
    ).toBe(false);
    const menu = table.get('[data-role-id="1"]').getComponent(MenuPopover);
    expect(
      menu
        .props('menuSections')
        .flatMap(section => section.items.map(item => item.action))
    ).toEqual(['edit', 'delete']);
    const dialog = wrapper.getComponent({ name: 'WootDeleteModal' });
    expect(dialog.props('show')).toBe(false);
    expect(state.dispatch).not.toHaveBeenCalledWith(
      'customRole/deleteCustomRole',
      1
    );
    await menu.vm.$emit('action', { action: 'delete' });
    await flushPromises();
    expect(dialog.props('show')).toBe(true);
    expect(state.dispatch).not.toHaveBeenCalledWith(
      'customRole/deleteCustomRole',
      1
    );
    await dialog.get('button').trigger('click');
    await flushPromises();
    expect(state.dispatch).toHaveBeenCalledWith(
      'customRole/deleteCustomRole',
      1
    );
    expect(
      state.dispatch.mock.calls.filter(
        ([action]) => action === 'customRole/deleteCustomRole'
      )
    ).toHaveLength(1);
    expect(dialog.props('show')).toBe(false);
    wrapper.unmount();
  }
);
it('retains flow navigation, category and active updates', async () => {
  const wrapper = shallowMount(Flows, { global });
  const table = wrapper.getComponent(CompactTable);
  const row = table.props('rows')[0];
  expect(
    table
      .props('columns')
      .find(column => column.key === 'category')
      .value(row)
  ).toBe('Support');
  await table.vm.$emit('action', { row, action: 'edit' });
  expect(state.push).toHaveBeenCalledWith({
    name: 'flows_edit',
    params: { flowId: 1 },
  });
  // Render the switch slot to check the production update contract.
  const slot = wrapper
    .getComponent(ListTable)
    .vm.$slots['cell-active']({ row });
  const toggle = slot[0].children[0];
  toggle.props['onUpdate:modelValue'](false);
  await flushPromises();
  expect(state.dispatch).toHaveBeenCalledWith('flows/update', {
    id: 1,
    active: false,
  });
  wrapper.unmount();
});
it('retains rule summaries and instant switches', async () => {
  const wrapper = shallowMount(BusinessRules, { global });
  const table = wrapper.getComponent(CompactTable);
  const row = table.props('rows')[0];
  expect(
    table
      .props('columns')
      .find(column => column.key === 'summary')
      .value(row)
  ).toContain('BUSINESS_RULES.SUMMARY.STATUS');
  const slot = wrapper
    .getComponent(ListTable)
    .vm.$slots['cell-enabled']({ row });
  slot[0].props['onUpdate:modelValue'](false);
  await flushPromises();
  expect(state.updateAccount).toHaveBeenCalledWith(
    { business_rules: [expect.objectContaining({ enabled: false })] },
    { silent: true }
  );
  wrapper.unmount();
});
it('retains audit privacy labels and route pagination', async () => {
  const wrapper = shallowMount(AuditLogs, { global });
  const table = wrapper.getComponent(CompactTable);
  expect(table.props('columns').map(column => column.label)).toEqual([
    'AUDIT_LOGS.LIST.TABLE_HEADER.ACTIVITY',
    'AUDIT_LOGS.LIST.TABLE_HEADER.TIME',
    'AUDIT_LOGS.LIST.TABLE_HEADER.IP_ADDRESS',
  ]);
  expect(table.props('columns')[2].label).toBe(
    'AUDIT_LOGS.LIST.TABLE_HEADER.IP_ADDRESS'
  );
  expect(table.props('columns')[2].value(table.props('rows')[0])).toBe(
    'Demo location'
  );
  const pagination = wrapper.getComponent({ name: 'PaginationFooter' });
  expect(pagination.props('currentPage')).toBe(2);
  await pagination.vm.$emit('update:currentPage', 3);
  expect(state.push).toHaveBeenCalledWith(
    expect.objectContaining({
      name: 'auditlogs_list',
      query: expect.objectContaining({ page: 3 }),
    })
  );
  wrapper.unmount();
});
it('keeps integration fields allowlisted, inboxes, search and delete payloads', async () => {
  const wrapper = shallowMount(MultipleIntegrationHooks, {
    props: { integrationId: 'demo' },
    global,
  });
  const table = wrapper.getComponent(CompactTable);
  const row = table.props('rows')[0];
  expect(table.props('columns').map(column => column.key)).toEqual([
    'channel_name',
    'inbox',
  ]);
  expect(table.props('columns')[0].value(row)).toBe('Demo channel');
  expect(table.props('columns')[1].value(row)).toBe('Demo inbox');
  await table.vm.$emit('action', { row, action: 'delete' });
  expect(wrapper.emitted('delete')[0]).toEqual([row]);
  await wrapper
    .getComponent(ListToolbar)
    .vm.$emit('update:searchQuery', 'missing');
  expect(wrapper.findComponent(CompactTable).exists()).toBe(false);
  expect(wrapper.getComponent(ListNoResults).props('query')).toBe('missing');
  await wrapper
    .getComponent(ListToolbar)
    .vm.$emit('update:searchQuery', 'never-render');
  expect(wrapper.findComponent(CompactTable).exists()).toBe(false);
  await wrapper
    .getComponent(ListToolbar)
    .vm.$emit('update:searchQuery', 'inbox');
  expect(wrapper.getComponent(CompactTable).props('rows')).toHaveLength(1);
  wrapper.unmount();
});
it('retains webhook subscriptions and action payloads', async () => {
  const row = {
    id: 1,
    name: 'Demo endpoint',
    url: 'https://example.com/hook',
    subscriptions: ['message_created'],
  };
  const wrapper = shallowMount(WebhooksTable, {
    props: { rows: [row] },
    global,
  });
  const table = wrapper.getComponent(CompactTable);
  expect(table.props('columns')[2].value(row)).toContain('MESSAGE_CREATED');
  await table.vm.$emit('action', { row, action: 'edit' });
  await table.vm.$emit('action', { row, action: 'delete' });
  expect(wrapper.emitted('edit')[0]).toEqual([row]);
  expect(wrapper.emitted('delete')[0]).toEqual([row]);
  wrapper.unmount();
});
it('retains dashboard app URLs and action payloads', async () => {
  const row = {
    id: 1,
    title: 'Demo app',
    content: [{ url: 'https://example.com/app' }],
  };
  const wrapper = shallowMount(DashboardAppsTable, {
    props: { rows: [row] },
    global,
  });
  const table = wrapper.getComponent(CompactTable);
  expect(table.props('columns')[1].value(row)).toBe('https://example.com/app');
  await table.vm.$emit('action', { row, action: 'edit' });
  await table.vm.$emit('action', { row, action: 'delete' });
  expect(wrapper.emitted('edit')[0]).toEqual([row]);
  expect(wrapper.emitted('delete')[0]).toEqual([row]);
  wrapper.unmount();
});

it('localizes audit timestamps without dropping the year', () => {
  const wrapper = shallowMount(AuditLogs, { global });
  const table = wrapper.getComponent(CompactTable);
  const row = { created_at: 1798090260 };
  const label = table
    .props('columns')
    .find(column => column.key === 'created_at')
    .value(row);
  const localHour = new Date(row.created_at * 1000).getHours();
  expect(label).toBe('24 dic 2026, ' + localHour + ':31');
  expect(table.vm.$slots.meta({ row })[0].children).toContain(label);
  wrapper.unmount();
});

it('confirms rule removal and preserves the account settings contract', async () => {
  const wrapper = shallowMount(BusinessRules, { global });
  const table = wrapper.getComponent(CompactTable);
  await table.vm.$emit('action', {
    row: table.props('rows')[0],
    action: 'delete',
  });
  expect(state.updateAccount).not.toHaveBeenCalled();
  const dialog = wrapper
    .findAllComponents({ name: 'Dialog' })
    .find(item => item.props('type') === 'alert');
  expect(dialog.exists()).toBe(true);
  await dialog.vm.$emit('confirm');
  await flushPromises();
  expect(state.updateAccount).toHaveBeenCalledWith(
    { business_rules: [] },
    { silent: true }
  );
  wrapper.unmount();
});
