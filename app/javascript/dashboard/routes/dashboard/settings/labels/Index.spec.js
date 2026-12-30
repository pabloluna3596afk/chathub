import { flushPromises, mount, shallowMount } from '@vue/test-utils';
import { createMemoryHistory, createRouter } from 'vue-router';
import Index from './Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import { useAlert } from 'dashboard/composables';
import LabelsAPI from 'dashboard/api/labels';
import LabelUsage from './LabelUsage.vue';

const { isAdmin } = vi.hoisted(() => ({ isAdmin: { value: true } }));

vi.mock('vue-i18n', async () => {
  const { ref } = await import('vue');
  return { useI18n: () => ({ t: key => key, locale: ref('en') }) };
});
vi.mock('@vueuse/core', async importOriginal => {
  const actual = await importOriginal();
  const { ref } = await import('vue');
  return {
    ...actual,
    useElementSize: () => ({ width: ref(1440), height: ref(1000) }),
  };
});
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', async () => {
  const { computed } = await import('vue');
  return { useAdmin: () => ({ isAdmin: computed(() => isAdmin.value) }) };
});
vi.mock('dashboard/api/labels', () => ({
  default: { getConversationCounts: vi.fn() },
}));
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

const router = createRouter({
  history: createMemoryHistory(),
  routes: [
    { path: '/', component: { template: '<div />' } },
    {
      name: 'label_conversations',
      path: '/accounts/:accountId/label/:label',
      component: { template: '<div />' },
    },
    {
      name: 'labels_list',
      path: '/accounts/:accountId/settings/labels/list',
      component: { template: '<div />' },
    },
  ],
});

const mountIndex = (dispatch, mounter = shallowMount) =>
  mounter(Index, {
    global: {
      renderStubDefaultSlot: true,
      mocks: { $t: key => key },
      plugins: [
        router,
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
        ListTable: false,
        SettingsPresetLibrary: true,
        WootLabel: { props: ['title'], template: '<b>{{ title }}</b>' },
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
  beforeEach(async () => {
    sessionStorage.clear();
    isAdmin.value = true;
    useAlert.mockClear();
    LabelsAPI.getConversationCounts.mockResolvedValue({
      data: { payload: { 1: 42 } },
    });
    await router.push('/accounts/3/settings/labels/list');
  });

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
    expect(table.props('columns').map(column => column.key)).toEqual([
      'title',
      'description',
      'conversations',
      'sidebar',
    ]);
    await wrapper
      .getComponent(ListToolbar)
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

  it('shows the list first and links the counted conversations later', async () => {
    const wrapper = mountIndex(vi.fn().mockResolvedValue(), mount);
    const usages = () => wrapper.findAllComponents(LabelUsage);
    expect(wrapper.text()).toContain('billing');
    expect(usages()[0].props('count')).toBeNull();

    await flushPromises();
    const link = usages()[0].get('a');
    expect(link.text()).toBe('42');
    expect(link.attributes('href')).toBe(
      '/accounts/3/label/billing?status=all&assignee_type=all'
    );
    expect(usages()[1].text()).toBe('LABEL_MGMT.USAGE.NONE');
    expect(usages()[1].find('a').exists()).toBe(false);
    wrapper.unmount();
  });

  it('keeps the list when the count fails', async () => {
    LabelsAPI.getConversationCounts.mockRejectedValue(new Error('500'));
    const wrapper = mountIndex(vi.fn().mockResolvedValue(), mount);
    await flushPromises();
    expect(
      wrapper.findAllComponents(LabelUsage).map(usage => usage.text())
    ).toEqual(['—', '—']);
    expect(wrapper.text()).toContain('urgent');
    wrapper.unmount();
  });

  it('saves the menu switch at once and goes back when it fails', async () => {
    let reject;
    const dispatch = vi.fn(name =>
      name === 'labels/update'
        ? new Promise((_, fail) => {
            reject = fail;
          })
        : Promise.resolve()
    );
    const wrapper = mountIndex(dispatch, mount);
    const toggle = wrapper.findAllComponents(Switch)[1];
    expect(toggle.attributes('aria-label')).toBe(
      'LABEL_MGMT.LIST.TOGGLE_SIDEBAR'
    );
    expect(toggle.attributes('aria-checked')).toBe('false');

    await toggle.trigger('click');
    expect(dispatch).toHaveBeenCalledWith('labels/update', {
      id: 2,
      show_on_sidebar: true,
    });
    expect(toggle.attributes('aria-checked')).toBe('true');

    reject(new Error('500'));
    await flushPromises();
    expect(toggle.attributes('aria-checked')).toBe('false');
    expect(useAlert).toHaveBeenCalledWith('LABEL_MGMT.EDIT.API.ERROR_MESSAGE');
    wrapper.unmount();
  });

  it('disables the switch for who cannot edit labels', () => {
    isAdmin.value = false;
    const wrapper = mountIndex(vi.fn().mockResolvedValue(), mount);
    wrapper.findAllComponents(Switch).forEach(toggle => {
      expect(toggle.attributes('disabled')).toBeDefined();
    });
    wrapper.unmount();
  });
});
