import { shallowMount } from '@vue/test-utils';
import { reactive } from 'vue';
import { createI18n } from 'vue-i18n';
import TaskList from '../TaskList.vue';
import enTasks from 'dashboard/i18n/locale/en/internalTasks.json';
import esTasks from 'dashboard/i18n/locale/es/internalTasks.json';
import enToolbar from 'dashboard/i18n/locale/en/listToolbar.json';
import esToolbar from 'dashboard/i18n/locale/es/listToolbar.json';

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
  useRouter: () => ({ push: vi.fn(), replace: vi.fn() }),
}));

describe.each(['en', 'es'])('task result counts in %s', locale => {
  let wrapper;
  let store;

  beforeEach(() => {
    store = {
      state: { internalTasks: { listQuery: {} } },
      getters: reactive({
        getUISettings: {},
        'internalTasks/getAccountTasks': [],
        'internalTasks/getTabCounts': { mine: 6, unclaimed: 4, all: 10 },
        'internalTasks/getTotal': 3,
        'internalTasks/getGroupCounts': { today: 2, upcoming: 1 },
        'internalTasks/getTimezone': 'America/Guayaquil',
        'internalTasks/getUIFlags': { isFetchingList: false },
        'teams/getTeams': [],
      }),
      dispatch: vi.fn().mockImplementation((action, payload) => {
        if (action === 'updateUISettings')
          store.getters.getUISettings = payload.uiSettings;
        return Promise.resolve();
      }),
      commit: vi.fn(),
    };
    wrapper = shallowMount(TaskList, {
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale,
            messages: {
              en: { ...enTasks, ...enToolbar },
              es: { ...esTasks, ...esToolbar },
            },
          }),
        ],
        config: { globalProperties: { $store: store } },
        stubs: {
          ListToolbar: {
            name: 'ListToolbar',
            props: ['filters'],
            template: '<div><slot name="filterExtra" /></div>',
          },
        },
      },
    });
  });

  afterEach(() => wrapper.unmount());

  it('shows no extra count without filters, including when changing sort', async () => {
    expect(wrapper.find('[data-testid="task-filter-count"]').exists()).toBe(
      false
    );
    wrapper
      .findComponent({ name: 'ListToolbar' })
      .vm.$emit('filterChange', 'sort', 'priority');
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-testid="task-filter-count"]').exists()).toBe(
      false
    );
  });

  it.each([
    ['priority', ['urgent']],
    ['team', [7]],
    ['status', ['pending', 'blocked']],
  ])(
    'compares %s results with the open queue and clears the label',
    async (key, value) => {
      const toolbar = wrapper.findComponent({ name: 'ListToolbar' });
      toolbar.vm.$emit('filterChange', key, value);
      await wrapper.vm.$nextTick();
      expect(wrapper.get('[role="status"]').text()).toBe(
        locale === 'es' ? '3 de 6' : '3 of 6'
      );
      const tabs = wrapper.findComponent({ name: 'TabBar' });
      expect(tabs.props('tabs').map(tab => tab.count)).toEqual([6, 4, 10]);
      tabs.vm.$emit('tabChanged', tabs.props('tabs')[1]);
      await wrapper.vm.$nextTick();
      expect(wrapper.get('[role="status"]').text()).toBe(
        locale === 'es' ? '3 de 4' : '3 of 4'
      );
      toolbar.vm.$emit('clear');
      await wrapper.vm.$nextTick();
      expect(wrapper.find('[data-testid="task-filter-count"]').exists()).toBe(
        false
      );
    }
  );

  it.each([['completed'], ['cancelled'], ['pending', 'completed']])(
    'uses results without an open denominator for %s',
    async (...statuses) => {
      wrapper
        .findComponent({ name: 'ListToolbar' })
        .vm.$emit('filterChange', 'status', statuses);
      await wrapper.vm.$nextTick();
      expect(wrapper.get('[role="status"]').text()).toBe(
        locale === 'es' ? '3 resultados' : '3 results'
      );
      store.getters['internalTasks/getGroupCounts'] = { no_date: 1 };
      await wrapper.vm.$nextTick();
      expect(wrapper.get('[role="status"]').text()).toBe(
        locale === 'es' ? '1 resultado' : '1 result'
      );
      store.getters['internalTasks/getGroupCounts'] = {};
      await wrapper.vm.$nextTick();
      expect(wrapper.get('[role="status"]').text()).toBe(
        locale === 'es' ? '0 resultados' : '0 results'
      );
    }
  );

  it('uses all filtered server groups in board mode, independent of loaded list rows', async () => {
    await wrapper.setProps({ boardMode: true });
    store.getters['internalTasks/getTabCounts'] = {
      mine: 160,
      unclaimed: 4,
      all: 170,
    };
    store.getters['internalTasks/getGroupCounts'] = { overdue: 90, today: 30 };
    wrapper
      .findComponent({ name: 'ListToolbar' })
      .vm.$emit('filterChange', 'priority', ['urgent']);
    await wrapper.vm.$nextTick();
    expect(wrapper.get('[role="status"]').text()).toBe(
      locale === 'es' ? '120 de 160' : '120 of 160'
    );
    expect(store.dispatch).toHaveBeenCalledWith('internalTasks/fetchTabCounts');
  });
});
