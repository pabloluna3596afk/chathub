import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import AgentSelector from './AgentSelector.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const viewport = vi.hoisted(() => ({ mobile: false }));
vi.mock('@vueuse/core', async original => ({
  ...(await original()),
  useBreakpoints: () => ({ smaller: () => ref(viewport.mobile) }),
}));
const agents = [
  { id: 3, name: 'Ana', email: 'ana@example.test' },
  { id: 7, name: 'Leo', email: 'leo@example.test' },
];

describe('team agent selection', () => {
  it.each([false, true])(
    'keeps names, emails and selection at mobile=%s',
    async mobile => {
      viewport.mobile = mobile;
      const update = vi.fn();
      const wrapper = mount(AgentSelector, {
        props: {
          agentList: agents,
          selectedAgents: [3],
          updateSelectedAgents: update,
          submitButtonText: 'Save',
        },
      });
      expect(wrapper.text()).toContain('Ana');
      expect(wrapper.text()).toContain('leo@example.test');
      const table = wrapper.getComponent(CompactTable);
      table.vm.$emit('toggleRow', { id: 7, value: true });
      expect(update).toHaveBeenLastCalledWith([3, 7]);
      table.vm.$emit('toggleAll', true);
      expect(update).toHaveBeenLastCalledWith([3, 7]);
      await wrapper.setProps({ selectedAgents: [3, 7] });
      table.vm.$emit('toggleAll', false);
      expect(update).toHaveBeenLastCalledWith([]);
      wrapper.unmount();
    }
  );
});
