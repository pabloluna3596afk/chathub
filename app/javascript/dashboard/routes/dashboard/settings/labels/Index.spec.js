import { shallowMount } from '@vue/test-utils';
import Index from './Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('./AddLabel.vue', () => ({
  default: { name: 'AddLabel', template: '<div />' },
}));
vi.mock('./EditLabel.vue', () => ({
  default: {
    name: 'EditLabel',
    props: ['selectedResponse'],
    template: '<div />',
  },
}));
vi.mock('../components/BaseSettingsHeader.vue', () => ({
  default: {
    name: 'BaseSettingsHeader',
    emits: ['update:searchQuery'],
    template: '<div />',
  },
}));

const labels = [
  {
    id: 1,
    title: 'billing',
    description: 'Payment question',
    color: '#123456',
    show_on_sidebar: true,
  },
  {
    id: 2,
    title: 'urgent',
    description: 'Needs quick attention',
    color: '#abcdef',
    show_on_sidebar: false,
  },
];

const mountIndex = dispatch =>
  shallowMount(Index, {
    global: {
      renderStubDefaultSlot: true,
      mocks: { $t: key => key },
      plugins: [
        app => {
          app.config.globalProperties.$store = {
            dispatch,
            getters: {
              'labels/getLabels': labels,
              'labels/getUIFlags': { isFetching: false },
            },
          };
        },
      ],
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
        WootModal: { template: '<div><slot/></div>' },
        WootDeleteModal: {
          name: 'WootDeleteModal',
          props: ['show', 'onConfirm'],
          template: '<button @click="onConfirm">Confirm</button>',
        },
      },
    },
  });

describe('Labels responsive list', () => {
  it('passes label data and menus to the shared table and retains search', async () => {
    const wrapper = mountIndex(vi.fn().mockResolvedValue());
    const table = wrapper.getComponent(CompactTable);
    expect(table.props('rows')).toEqual(labels);
    expect(table.props('rowLabel')(labels[0])).toBe('billing');
    expect(
      table
        .props('rowActions')(labels[0])
        .map(item => item.action)
    ).toEqual(['edit', 'delete']);
    expect(
      table
        .props('columns')
        .find(column => column.key === 'sidebar')
        .value(labels[0])
    ).toBe('CHOICE_TOGGLE.YES');
    await wrapper
      .getComponent({ name: 'BaseSettingsHeader' })
      .vm.$emit('update:searchQuery', 'urgent');
    expect(table.props('rows')).toEqual([labels[1]]);
    wrapper.unmount();
  });

  it('opens the existing edit and delete confirmation flows from a card', async () => {
    const dispatch = vi.fn().mockResolvedValue();
    const wrapper = mountIndex(dispatch);
    const card = wrapper.getComponent(CompactTable);

    await card.vm.$emit('action', { row: labels[0], action: 'edit' });
    expect(
      wrapper.getComponent({ name: 'EditLabel' }).props('selectedResponse')
    ).toEqual(labels[0]);

    await card.vm.$emit('action', { row: labels[0], action: 'delete' });
    const dialog = wrapper.getComponent({ name: 'WootDeleteModal' });
    expect(dialog.props('show')).toBe(true);
    expect(dispatch).not.toHaveBeenCalledWith('labels/delete', 1);
    await dialog.trigger('click');
    expect(dispatch).toHaveBeenCalledWith('labels/delete', 1);
    wrapper.unmount();
  });
});
