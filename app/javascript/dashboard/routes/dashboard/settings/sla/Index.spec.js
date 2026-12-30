import { shallowMount } from '@vue/test-utils';
import Index from './Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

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

const mountIndex = (dispatch, records = slas) =>
  shallowMount(Index, {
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
      .getComponent({ name: 'BaseSettingsHeader' })
      .vm.$emit('update:searchQuery', 'standard');
    await wrapper.vm.$nextTick();
    cards = wrapper.findAll('[data-compact-card]');
    expect(cards).toHaveLength(1);
    expect(cards[0].text()).toContain('Standard');
    expect(wrapper.getComponent(CompactTable).props('rows')).toEqual([slas[1]]);
    wrapper.unmount();
  });

  it('shows an em dash for empty thresholds', () => {
    const [sla] = slas;
    const wrapper = mountIndex(vi.fn().mockResolvedValue(), [
      { ...sla, first_response_time_threshold: null },
    ]);

    expect(wrapper.get('[data-compact-card]').text()).toContain('—');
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
