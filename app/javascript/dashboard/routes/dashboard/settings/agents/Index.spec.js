import { mount } from '@vue/test-utils';
import Index from './Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';

vi.mock('vue-router', () => ({
  useRoute: () => ({ path: '/settings/agents', query: {} }),
  useRouter: () => ({ replace: vi.fn() }),
}));
vi.mock('@vueuse/core', async importOriginal => {
  const actual = await importOriginal();
  const { ref } = await import('vue');
  return {
    ...actual,
    useElementSize: () => ({ width: ref(1440), height: ref(1000) }),
  };
});

beforeEach(() => sessionStorage.clear());
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: {} } }),
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('./AddAgent.vue', () => ({
  default: { name: 'AddAgent', template: '<div />' },
}));
vi.mock('./EditAgent.vue', () => ({
  default: { name: 'EditAgent', props: ['id'], template: '<div />' },
}));
vi.mock('dashboard/components-next/page/PageLayout.vue', () => ({
  default: {
    name: 'PageLayout',
    template:
      '<div><slot name="title"/><slot name="moreInfo"/><slot name="toolbar"/><slot/></div>',
  },
}));

const agents = [
  {
    id: 1,
    name: 'Self',
    email: 'self@test.co',
    role: 'agent',
    confirmed: true,
    availability_status: 'online',
  },
  {
    id: 2,
    name: 'Admin',
    email: 'admin@test.co',
    role: 'administrator',
    confirmed: true,
    availability_status: 'busy',
  },
  {
    id: 3,
    name: 'Pending',
    email: 'pending@test.co',
    role: 'administrator',
    confirmed: false,
    availability_status: 'offline',
  },
  {
    id: 4,
    name: 'Custom',
    email: 'custom@test.co',
    role: 'agent',
    confirmed: true,
    custom_role_id: 9,
    availability_status: 'online',
  },
];

describe('Agents table integration', () => {
  it('preserves permissions, roles, status, search and existing edit/delete dialogs', async () => {
    const dispatch = vi.fn().mockResolvedValue();
    const wrapper = mount(Index, {
      global: {
        renderStubDefaultSlot: true,
        plugins: [
          app => {
            app.config.globalProperties.$store = {
              dispatch,
              getters: {
                'agents/getAgents': agents,
                'agents/getUIFlags': {},
                getCurrentUserID: 1,
                'customRole/getCustomRoles': [
                  {
                    id: 9,
                    name: 'Support',
                    permissions: ['conversation_manage'],
                  },
                ],
              },
            };
          },
        ],
        stubs: {
          CustomBrandPolicyWrapper: { template: '<div><slot /></div>' },
          WootLoadingState: { template: '<div />' },
          Avatar: { template: '<div><slot name="badge"/></div>' },
          WootModal: { template: '<div><slot/></div>' },
          WootDeleteModal: {
            name: 'WootDeleteModal',
            props: ['show', 'onConfirm'],
            template: '<button @click="onConfirm">Confirm</button>',
          },
        },
      },
    });
    const table = wrapper.getComponent(CompactTable);
    const rows = () => wrapper.findAll('tbody tr');
    const actionsOf = id =>
      table.props('rowActions')(agents.find(agent => agent.id === id));
    expect(actionsOf(1)).toEqual([]);
    expect(actionsOf(2).map(item => item.action)).toEqual(['edit']);
    expect(actionsOf(3).map(item => item.action)).toEqual(['edit', 'delete']);
    expect(rows()[3].text()).toContain('Support');
    expect(
      rows()[3].get('td:nth-child(3) span').attributes('data-tip')
    ).toContain('CUSTOM_ROLE.PERMISSIONS.CONVERSATION_MANAGE');
    expect(
      wrapper.findAll('[data-agent-availability]').map(dot => dot.classes())
    ).toEqual([
      expect.arrayContaining(['bg-n-teal-10', 'ring-2']),
      expect.arrayContaining(['bg-n-amber-10', 'ring-2']),
      expect.arrayContaining(['bg-n-slate-9', 'ring-2']),
      expect.arrayContaining(['bg-n-teal-10', 'ring-2']),
    ]);
    await table.vm.$emit('action', { row: agents[3], action: 'edit' });
    await wrapper.vm.$nextTick();
    expect(wrapper.getComponent({ name: 'EditAgent' }).props('id')).toBe(4);
    await table.vm.$emit('action', { row: agents[2], action: 'delete' });
    await wrapper.vm.$nextTick();
    const dialog = wrapper.getComponent({ name: 'WootDeleteModal' });
    expect(dialog.props('show')).toBe(true);
    expect(dispatch).not.toHaveBeenCalledWith(
      'agents/delete',
      expect.anything()
    );
    dispatch.mockReturnValue(new Promise(() => {}));
    await dialog.trigger('click');
    expect(dispatch).toHaveBeenCalledWith('agents/delete', 3);
    expect(actionsOf(3).every(item => item.disabled)).toBe(true);
    await wrapper
      .getComponent(SearchInput)
      .vm.$emit('update:modelValue', 'custom@test.co');
    await wrapper.vm.$nextTick();
    await vi.waitFor(() => expect(rows()).toHaveLength(1));
    expect(rows()[0].text()).toContain('Custom');
    wrapper.unmount();
  });
});
