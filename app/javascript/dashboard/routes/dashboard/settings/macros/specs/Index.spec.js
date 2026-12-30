import { shallowMount, flushPromises } from '@vue/test-utils';
import { vi } from 'vitest';
import { createMemoryHistory, createRouter } from 'vue-router';
import Index from '../Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';

const { macros, dispatch, accountState } = vi.hoisted(() => ({
  accountState: {
    features: { macros: true },
    isCloud: true,
    userType: 'User',
  },
  macros: [
    {
      id: 1,
      name: 'Close conversation',
      folder: 'Support',
      visibility: 'global',
      created_by: { id: 3, available_name: 'Maya Chen' },
      actions: [
        { action_name: 'send_message', action_params: ['Bye'] },
        { action_name: 'resolve_conversation', action_params: [] },
      ],
    },
    {
      id: 2,
      name: 'Personal reply',
      folder: '',
      visibility: 'personal',
      created_by: { id: 7, available_name: 'Alex Rivera' },
      actions: [],
    },
  ],
  dispatch: vi.fn().mockResolvedValue(),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, values) => (values?.name ? `${key}: ${values.name}` : key),
  }),
}));
vi.mock('dashboard/helper/AnalyticsHelper/index', () => ({ default: {} }));
vi.mock('dashboard/api/channel/voice/twilioVoiceClient', () => ({
  default: {},
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStoreGetters: () => ({
    getCurrentAccountId: { value: 1 },
    'macros/getMacros': { value: macros },
    'macros/getUIFlags': { value: { isFetching: false } },
  }),
  useStore: () => ({ dispatch }),
  useMapGetter: key => {
    if (key === 'accounts/isFeatureEnabledonAccount') {
      return {
        value: (_accountId, flag) => Boolean(accountState.features[flag]),
      };
    }
    return {
      value: { id: 7, type: accountState.userType },
    };
  },
}));
vi.mock('dashboard/composables/useMacros', () => ({
  useMacros: () => ({ getMacroDropdownValues: () => [] }),
}));
vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({
    checkInstallationType: () => accountState.isCloud,
  }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: false }),
}));
vi.mock('dashboard/components-next/ListCard/ListCard.vue', () => ({
  default: {
    name: 'ListCard',
    props: ['title', 'subtitle', 'menuItems'],
    emits: ['action'],
    template: '<div><slot name="avatar"/><slot name="chips"/></div>',
  },
}));
vi.mock('dashboard/components-next/ListCard/InfoChip.vue', () => ({
  default: { name: 'InfoChip', template: '<span><slot/></span>' },
}));
vi.mock('dashboard/components-next/avatar/Avatar.vue', () => ({
  default: { name: 'Avatar', template: '<div />' },
}));
vi.mock('dashboard/components-next/button/Button.vue', () => ({
  default: { name: 'Button', template: '<button />' },
}));
vi.mock('../SettingsLayout.vue', () => ({
  default: {
    name: 'SettingsLayout',
    template: '<div><slot name="header"/><slot name="body"/></div>',
  },
}));
vi.mock('../components/BaseSettingsHeader.vue', () => ({
  default: {
    name: 'BaseSettingsHeader',
    emits: ['update:searchQuery', 'filterChange', 'clear'],
    template: '<div><slot name="tabs"/><slot name="count"/></div>',
  },
}));

const mountIndex = () => {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/', component: { template: '<div />' } },
      {
        name: 'macros_edit',
        path: '/macros/:macroId/edit',
        component: { template: '<div />' },
      },
      {
        name: 'billing_settings_index',
        path: '/accounts/:accountId/settings/billing',
        component: { template: '<div />' },
      },
    ],
  });
  vi.spyOn(router, 'push');
  const wrapper = shallowMount(Index, {
    global: {
      renderStubDefaultSlot: true,
      mocks: { $t: key => key },
      plugins: [router],
      stubs: {
        ListTable: false,
        ListCard: false,
        EmptyStateLayout: {
          name: 'EmptyStateLayout',
          props: ['title', 'subtitle'],
          template:
            '<section><h2>{{ title }}</h2><p>{{ subtitle }}</p><slot name="empty-state-item"/><slot name="actions"/></section>',
        },
        Button: {
          name: 'Button',
          props: ['label'],
          template: '<button @click="$emit(\'click\')">{{ label }}</button>',
        },
        SettingsLayout: {
          template: '<div><slot name="header"/><slot name="body"/></div>',
        },
        WootDeleteModal: {
          name: 'WootDeleteModal',
          props: ['show', 'onConfirm'],
          template: '<button @click="onConfirm">Confirm</button>',
        },
      },
    },
  });
  return { wrapper, router };
};

describe('Macros responsive list', () => {
  it('keeps the folder default order before a person chooses a column', () => {
    macros.reverse();
    let wrapper;
    try {
      ({ wrapper } = mountIndex());
      expect(
        wrapper
          .getComponent(CompactTable)
          .props('rows')
          .map(row => row.id)
      ).toEqual([1, 2]);
    } finally {
      wrapper?.unmount();
      macros.reverse();
    }
  });
  beforeEach(() => {
    sessionStorage.clear();
    dispatch.mockClear();
    accountState.features = { macros: true };
    accountState.isCloud = true;
    accountState.userType = 'User';
  });

  it('keeps sorted macros, public permissions and search in the shared table', async () => {
    const { wrapper } = mountIndex();
    const table = wrapper.getComponent(CompactTable);
    expect(table.props('rows').map(row => row.name)).toEqual([
      'Close conversation',
      'Personal reply',
    ]);
    const actions = table.props('rowActions');
    expect(actions(macros[0]).map(item => item.action)).toEqual([
      'edit',
      'duplicate',
    ]);
    expect(actions(macros[0])[0].label).toBe('MACROS.VIEW.TOOLTIP');
    expect(actions(macros[1]).map(item => item.action)).toEqual([
      'edit',
      'duplicate',
      'delete',
    ]);
    await wrapper
      .getComponent(ListToolbar)
      .vm.$emit('update:searchQuery', 'Close');
    expect(table.props('rows')).toEqual([macros[0]]);
    wrapper.unmount();
  });

  it('filters my macros by the creator the server sends, and by several folders', async () => {
    const { wrapper } = mountIndex();
    const header = wrapper.getComponent(ListToolbar);
    const rows = () => wrapper.getComponent(CompactTable).props('rows');
    header.vm.$emit('filterChange', 'audience', ['mine']);
    await flushPromises();
    expect(rows()).toEqual([macros[1]]);
    header.vm.$emit('filterChange', 'audience', ['global']);
    await flushPromises();
    expect(rows()).toEqual([macros[0]]);
    header.vm.$emit('clear');
    header.vm.$emit('filterChange', 'folder', ['Support', '']);
    await flushPromises();
    expect(rows()).toHaveLength(2);
    header.vm.$emit('filterChange', 'folder', ['']);
    await flushPromises();
    expect(rows()).toEqual([macros[1]]);
    wrapper.unmount();
  });

  it('shows what each macro does and who uses it', () => {
    const { wrapper } = mountIndex();
    const columns = wrapper.getComponent(CompactTable).props('columns');
    expect(columns.map(column => column.key)).toEqual([
      'name',
      'actions',
      'folder',
      'audience',
    ]);
    const valueOf = (key, row) =>
      columns.find(column => column.key === key).value(row);

    expect(valueOf('actions', macros[0])).toBe(
      'MACROS.SUMMARY.SEND_MESSAGE › MACROS.SUMMARY.RESOLVE_CONVERSATION'
    );
    expect(valueOf('actions', macros[1])).toBe('');
    expect(valueOf('audience', macros[0])).toBe('MACROS.AUDIENCE.EVERYONE');
    expect(valueOf('audience', macros[1])).toBe('MACROS.AUDIENCE.ONLY_YOU');
    expect(
      valueOf('audience', {
        visibility: 'personal',
        created_by: { id: 3, available_name: 'Maya Chen' },
      })
    ).toBe('Maya Chen');
    wrapper.unmount();
  });

  it('routes edit and keeps delete and duplicate actions on their existing flows', async () => {
    const { wrapper, router } = mountIndex();
    const globalCard = wrapper.getComponent(CompactTable);
    const personalCard = globalCard;

    await globalCard.vm.$emit('action', { row: macros[0], action: 'edit' });
    expect(router.push).toHaveBeenCalledWith({
      name: 'macros_edit',
      params: { macroId: 1 },
    });

    await personalCard.vm.$emit('action', {
      row: macros[1],
      action: 'duplicate',
    });
    expect(dispatch).toHaveBeenCalledWith(
      'macros/create',
      expect.objectContaining({
        name: 'Personal reply (copy)',
        visibility: 'personal',
        folder: '',
      })
    );

    await personalCard.vm.$emit('action', { row: macros[1], action: 'delete' });
    expect(
      wrapper.getComponent({ name: 'WootDeleteModal' }).props('show')
    ).toBe(true);
    expect(dispatch).not.toHaveBeenCalledWith('macros/delete', 2);
    await wrapper.getComponent({ name: 'WootDeleteModal' }).trigger('click');
    expect(dispatch).toHaveBeenCalledWith('macros/delete', 2);
    wrapper.unmount();
  });

  it('shows the locked preamble and routes the unlock button to billing without the plan feature', async () => {
    accountState.features.macros = false;
    const { wrapper, router } = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      true
    );
    expect(wrapper.text()).toContain('SIDEBAR.UPGRADE_PREVIEW.MACROS.TITLE');
    expect(wrapper.text()).toContain('SIDEBAR.UPGRADE_PREVIEW.UNLOCK');
    expect(dispatch).not.toHaveBeenCalledWith('macros/get');

    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(router.push).toHaveBeenCalledWith({
      name: 'billing_settings_index',
      params: { accountId: 1 },
    });
    wrapper.unmount();
  });

  it('keeps the regular macros page when the account has the plan feature', () => {
    const { wrapper } = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      false
    );
    expect(wrapper.getComponent(CompactTable).props('rows')).toHaveLength(2);
    expect(dispatch).toHaveBeenCalledWith('macros/get');
    wrapper.unmount();
  });

  it('does not show the upgrade preamble to Super Admin users', () => {
    accountState.userType = 'SuperAdmin';
    const { wrapper } = mountIndex();

    expect(wrapper.findComponent({ name: 'EmptyStateLayout' }).exists()).toBe(
      false
    );
    wrapper.unmount();
  });
});
