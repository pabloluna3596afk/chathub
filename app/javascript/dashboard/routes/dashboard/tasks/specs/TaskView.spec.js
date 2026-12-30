import { ref } from 'vue';
import { shallowMount, flushPromises } from '@vue/test-utils';
import { createRouter, createMemoryHistory } from 'vue-router';
import TaskView from '../TaskView.vue';

vi.mock('next/InternalTasks/TaskKanban.vue', () => ({
  default: { name: 'TaskKanban', props: ['filters'], template: '<div />' },
}));

vi.mock('next/InternalTasks/TaskList.vue', () => ({
  default: {
    name: 'TaskList',
    props: ['boardMode'],
    template:
      '<div><slot name="toolbar" /><slot name="board" :params="{ team_id: 7 }" /></div>',
  },
}));
vi.mock('next/InternalTasks/TaskDetail.vue', () => ({
  default: {
    name: 'TaskDetail',
    props: ['isOnExpandedLayout'],
    template: '<div />',
  },
}));
vi.mock('next/InternalTasks/ConversationTaskForm.vue', () => ({
  default: { name: 'ConversationTaskForm', template: '<div />' },
}));

const viewport = ref(1280);
const settings = ref({});
const updateUISettings = patch => {
  settings.value = { ...settings.value, ...patch };
};
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: settings, updateUISettings }),
}));
vi.mock('@vueuse/core', async original => ({
  ...(await original()),
  useWindowSize: () => ({ width: viewport }),
}));

beforeEach(() => {
  settings.value = {};
  viewport.value = 1280;
});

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

describe('remembered task views', () => {
  afterEach(() => {
    settings.value = {};
  });

  it.each([
    [{ internal_tasks_view: 'board' }, '', true],
    [{ internal_tasks_view: 'board' }, '?view=list', false],
    [{ internal_tasks_view: 'list' }, '?view=board', true],
  ])(
    'restores preferences and lets the shared URL win (%j, %s)',
    async (saved, query, boardMode) => {
      settings.value = saved;
      const router = createRouter({
        history: createMemoryHistory(),
        routes: [{ path: '/:accountId', component: TaskView }],
      });
      await router.push('/3' + query);
      const wrapper = shallowMount(TaskView, {
        global: {
          plugins: [router],
          config: { globalProperties: { $store: { dispatch: vi.fn() } } },
        },
      });
      expect(
        wrapper.findComponent({ name: 'TaskList' }).props('boardMode')
      ).toBe(boardMode);
      wrapper.unmount();
    }
  );

  it('saves a choice, preserves unrelated query values and reacts to navigation', async () => {
    const router = createRouter({
      history: createMemoryHistory(),
      routes: [{ path: '/:accountId', component: TaskView }],
    });
    await router.push('/3?tab=unclaimed');
    const wrapper = shallowMount(TaskView, {
      global: {
        plugins: [router],
        stubs: {
          TaskList: {
            name: 'TaskList',
            props: ['boardMode'],
            template: '<div><slot name="toolbar" /></div>',
          },
        },
        config: { globalProperties: { $store: { dispatch: vi.fn() } } },
      },
    });
    wrapper
      .findComponent({ name: 'TabBar' })
      .vm.$emit('tabChanged', { action: 'board' });
    await flushPromises();
    expect(settings.value.internal_tasks_view).toBe('board');
    expect(router.currentRoute.value.query).toEqual({
      tab: 'unclaimed',
      view: 'board',
    });
    await router.push('/3?view=list');
    await flushPromises();
    expect(wrapper.findComponent({ name: 'TaskList' }).props('boardMode')).toBe(
      false
    );
    wrapper.unmount();
  });
});
