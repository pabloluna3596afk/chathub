import { mount } from '@vue/test-utils';
import Index from './Index.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const state = vi.hoisted(() => ({ store: null }));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  return {
    useStore: () => state.store,
    useMapGetter: key => computed(() => state.store.getters[key]),
  };
});
vi.mock('vue-router', () => ({ useRoute: () => ({ path: '/settings/sla' }) }));
beforeEach(() => sessionStorage.clear());

vi.mock('@vueuse/core', async importOriginal => {
  const { ref } = await import('vue');
  return {
    ...(await importOriginal()),
    useBreakpoints: () => ({ smaller: () => ref(true) }),
  };
});

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('./AddSLA.vue', () => ({
  default: { name: 'AddSLA', template: '<div />' },
}));
vi.mock('./SLAPaywallEnterprise.vue', () => ({
  default: { name: 'SLAPaywallEnterprise', template: '<div />' },
}));

const slas = [
  {
    id: 1,
    name: 'Priority support',
    description: 'High priority customers',
    only_during_business_hours: true,
    first_response_time_threshold: 300,
    next_response_time_threshold: 600,
    resolution_time_threshold: 3600,
  },
  {
    id: 2,
    name: 'Standard',
    description: 'All other customers',
    only_during_business_hours: false,
    first_response_time_threshold: 600,
    next_response_time_threshold: 1200,
    resolution_time_threshold: 7200,
  },
];

const mountIndex = (dispatch, records = slas) => {
  state.store = {
    dispatch,
    getters: {
      'globalConfig/isOnChatwootCloud': false,
      'accounts/isFeatureEnabledonAccount': () => true,
      'sla/getSLA': records,
      'sla/getUIFlags': { isFetching: false },
      getCurrentUser: { type: 'User' },
      getCurrentAccountId: 5,
    },
  };
  return mount(Index, {
    global: {
      renderStubDefaultSlot: true,
      stubs: {
        SettingsLayout: {
          template:
            '<div><slot name="header"/><slot name="body"/><slot/></div>',
        },
        BaseSettingsHeader: {
          name: 'BaseSettingsHeader',
          emits: ['update:searchQuery'],
          template: '<div />',
        },
        CompactTable: false,
        ListTable: false,
        ListToolbar: true,
        PaginationFooter: true,
        CompactTableActions: true,
        WootModal: { template: '<div><slot/></div>' },
        WootDeleteModal: {
          name: 'WootDeleteModal',
          props: ['show', 'onConfirm'],
          template: '<button @click="onConfirm">Confirm</button>',
        },
      },
      mocks: {
        $t: key => key,
        $router: { push: vi.fn() },
        $store: {
          dispatch,
          getters: {
            'globalConfig/isOnChatwootCloud': false,
            'accounts/isFeatureEnabledonAccount': () => true,
            'sla/getSLA': records,
            'sla/getUIFlags': { isFetching: false },
            getCurrentUser: { type: 'User' },
            getCurrentAccountId: 5,
          },
        },
      },
    },
  });
};

describe('SLA responsive list', () => {
  it('keeps the mobile cards and desktop table on the filtered SLA list', async () => {
    const wrapper = mountIndex(vi.fn().mockResolvedValue());
    let cards = wrapper.findAll('[data-compact-card]');
    expect(cards.map(card => card.get('span.font-medium').text())).toEqual([
      'Priority support',
      'Standard',
    ]);
    expect(
      wrapper
        .getComponent(CompactTable)
        .props('rowActions')(slas[0])
        .map(item => item.action)
    ).toEqual(['delete']);
    expect(cards[0].text()).toContain('SLA.LIST.BUSINESS_HOURS_ON');
    expect(cards[0].text()).toContain('SLA.LIST.TABLE_HEADER.BUSINESS_HOURS');
    expect(cards[0].text()).toContain('SLA.LIST.TABLE_HEADER.FIRST_RESPONSE');
    expect(cards[0].text()).toContain('SLA.LIST.TABLE_HEADER.NEXT_RESPONSE');
    expect(cards[0].text()).toContain('SLA.LIST.TABLE_HEADER.RESOLUTION');
    expect(cards[0].text()).toContain('5m');
    const table = wrapper.getComponent(CompactTable);
    expect(
      table
        .props('columns')
        .slice(2)
        .map(column => column.label)
    ).toEqual([
      'SLA.LIST.TABLE_HEADER.FIRST_RESPONSE',
      'SLA.LIST.TABLE_HEADER.NEXT_RESPONSE',
      'SLA.LIST.TABLE_HEADER.RESOLUTION',
    ]);
    expect(table.props('rows')).toEqual(slas);

    await wrapper
      .getComponent(ListToolbar)
      .vm.$emit('update:searchQuery', 'standard');
    await wrapper.vm.$nextTick();
    cards = wrapper.findAll('[data-compact-card]');
    expect(cards).toHaveLength(1);
    expect(cards[0].text()).toContain('Standard');
    expect(wrapper.getComponent(CompactTable).props('rows')).toEqual([slas[1]]);
    wrapper.unmount();
  });

  it('leaves empty thresholds blank', () => {
    const [sla] = slas;
    const wrapper = mountIndex(vi.fn().mockResolvedValue(), [
      { ...sla, first_response_time_threshold: null },
    ]);

    const column = wrapper
      .getComponent(CompactTable)
      .props('columns')
      .find(item => item.key === 'first_response_time_threshold');
    expect(column.value({ first_response_time_threshold: null })).toBe('');
    expect(wrapper.get('[data-compact-card]').text()).not.toContain('—');
    expect(wrapper.findComponent(ListTable).exists()).toBe(true);
    wrapper.unmount();
  });

  it('opens the existing confirmation before deleting from a card', async () => {
    const dispatch = vi.fn().mockResolvedValue();
    const wrapper = mountIndex(dispatch);
    const table = wrapper.getComponent(CompactTable);

    await table.vm.$emit('action', { row: slas[0], action: 'delete' });
    const dialog = wrapper.getComponent({ name: 'WootDeleteModal' });
    expect(dialog.props('show')).toBe(true);
    expect(dispatch).not.toHaveBeenCalledWith('sla/delete', 1);
    await dialog.trigger('click');
    expect(dispatch).toHaveBeenCalledWith('sla/delete', 1);
    wrapper.unmount();
  });
});
