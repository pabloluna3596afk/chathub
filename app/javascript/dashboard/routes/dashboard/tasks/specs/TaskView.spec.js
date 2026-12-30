import { ref } from 'vue';
import { shallowMount, flushPromises } from '@vue/test-utils';
import { createRouter, createMemoryHistory } from 'vue-router';
import TaskView from '../TaskView.vue';

const viewport = ref(1280);
vi.mock('@vueuse/core', async original => ({
  ...(await original()),
  useWindowSize: () => ({ width: viewport }),
}));

describe('task workspace panels', () => {
  it.each([390, 1280])(
    'keeps the list beside the detail only on desktop (%i)',
    async width => {
      viewport.value = width;
      const router = createRouter({
        history: createMemoryHistory(),
        routes: [{ path: '/:accountId/:taskId?', component: TaskView }],
      });
      await router.push('/3/42');
      const wrapper = shallowMount(TaskView, {
        props: { taskId: '42' },
        global: {
          plugins: [router],
          stubs: {
            TaskList: {
              name: 'TaskList',
              props: ['boardMode'],
              template:
                '<div><slot name="toolbar" /><slot name="board" :params="{ team_id: 7 }" /></div>',
            },
            TaskKanban: {
              name: 'TaskKanban',
              props: ['filters'],
              template: '<div><slot name="toolbar" /></div>',
            },
          },
          config: { globalProperties: { $store: { dispatch: vi.fn() } } },
        },
      });
      expect(
        wrapper
          .findComponent({ name: 'TaskDetail' })
          .props('isOnExpandedLayout')
      ).toBe(width < 768);
      expect(wrapper.findComponent({ name: 'TaskList' }).exists()).toBe(
        width >= 768
      );
      expect(wrapper.findComponent({ name: 'TaskKanban' }).exists()).toBe(
        false
      );
      await wrapper.setProps({ taskId: 0 });
      expect(wrapper.findComponent({ name: 'TaskList' }).exists()).toBe(true);
      expect(wrapper.findComponent({ name: 'TaskDetail' }).exists()).toBe(
        false
      );
      wrapper
        .findComponent({ name: 'TabBar' })
        .vm.$emit('tabChanged', { action: 'board' });
      await flushPromises();
      expect(wrapper.findComponent({ name: 'TaskKanban' }).exists()).toBe(true);
      expect(wrapper.findComponent({ name: 'TaskList' }).exists()).toBe(true);
      expect(
        wrapper.findComponent({ name: 'TaskList' }).props('boardMode')
      ).toBe(true);
      expect(
        wrapper.findComponent({ name: 'TaskKanban' }).props('filters')
      ).toEqual({ team_id: 7 });
      wrapper.unmount();
    }
  );
});
