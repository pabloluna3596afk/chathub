import { shallowMount, flushPromises } from '@vue/test-utils';
import { reactive, ref } from 'vue';
import TaskList from '../TaskList.vue';

const settings = ref({});
const route = reactive({ params: { accountId: '1' }, query: {} });
const replace = vi.fn(({ query }) => {
  route.query = query;
});
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ replace, push: vi.fn() }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: settings,
    updateUISettings: patch => {
      settings.value = { ...settings.value, ...patch };
    },
  }),
}));

let wrapper;
let store;
beforeEach(() => {
  settings.value = {};
  route.query = {};
  replace.mockImplementation(({ query }) => {
    route.query = query;
  });
  store = {
    state: { internalTasks: { listQuery: {} } },
    getters: {
      'internalTasks/getAccountTasks': [],
      'internalTasks/getTabCounts': {},
      'internalTasks/getTotal': 0,
      'internalTasks/getGroupCounts': {},
      'internalTasks/getTimezone': 'America/Guayaquil',
      'internalTasks/getUIFlags': {},
      'teams/getTeams': [],
    },
    dispatch: vi.fn().mockResolvedValue(),
    commit: vi.fn(),
  };
});
afterEach(() => wrapper?.unmount());

it.each([
  ['mine', 0],
  ['unclaimed', 1],
  ['team', 2],
])('restores the saved %s queue', (key, index) => {
  settings.value = { internal_tasks_tab: key };
  wrapper = shallowMount(TaskList, {
    global: { config: { globalProperties: { $store: store } } },
  });
  expect(
    wrapper.findComponent({ name: 'TabBar' }).props('initialActiveTab')
  ).toBe(index);
});

it('gives the URL priority over saved preferences and retained Vuex state', async () => {
  settings.value = { internal_tasks_tab: 'team' };
  route.query = { tab: 'unclaimed' };
  store.state.internalTasks.listQuery = { page: 1, assigned_to: 'me' };
  wrapper = shallowMount(TaskList, {
    global: { config: { globalProperties: { $store: store } } },
  });
  expect(
    wrapper.findComponent({ name: 'TabBar' }).props('initialActiveTab')
  ).toBe(1);
  expect(store.dispatch).toHaveBeenCalledWith(
    'internalTasks/fetchAccountTasks',
    expect.objectContaining({ unclaimed: true })
  );
  route.query = { tab: 'mine' };
  await flushPromises();
  expect(
    wrapper.findComponent({ name: 'TabBar' }).props('initialActiveTab')
  ).toBe(0);
});

it('remembers an explicit choice after remount, independently for the next person', async () => {
  route.query = { view: 'board' };
  wrapper = shallowMount(TaskList, {
    global: { config: { globalProperties: { $store: store } } },
  });
  const tabs = wrapper.findComponent({ name: 'TabBar' });
  tabs.vm.$emit('tabChanged', tabs.props('tabs')[2]);
  await flushPromises();
  expect(settings.value.internal_tasks_tab).toBe('team');
  expect(route.query).toEqual({ tab: 'team', view: 'board' });
  wrapper.unmount();
  route.query = {};
  wrapper = shallowMount(TaskList, {
    global: { config: { globalProperties: { $store: store } } },
  });
  expect(
    wrapper.findComponent({ name: 'TabBar' }).props('initialActiveTab')
  ).toBe(2);
  wrapper.unmount();
  settings.value = {};
  wrapper = shallowMount(TaskList, {
    global: { config: { globalProperties: { $store: store } } },
  });
  expect(
    wrapper.findComponent({ name: 'TabBar' }).props('initialActiveTab')
  ).toBe(0);
});
