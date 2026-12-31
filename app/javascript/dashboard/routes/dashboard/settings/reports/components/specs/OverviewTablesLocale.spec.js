import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { nextTick, ref } from 'vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import AgentTable from '../overview/AgentTable.vue';
import TeamTable from '../overview/TeamTable.vue';
import enReport from 'dashboard/i18n/locale/en/report.json';
import esReport from 'dashboard/i18n/locale/es/report.json';

vi.mock('dashboard/components-next/filter/inputs/FilterSelect.vue', () => ({
  default: {
    name: 'FilterSelect',
    props: ['options'],
    template: '<div>{{ options[0].label }}</div>',
  },
}));

const saved = vi.hoisted(() => ({ update: vi.fn() }));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: ref({}),
    updateUISettings: saved.update,
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => ref(key === 'teams/getTeams' ? [] : false),
}));

const mountTable = (component, props, i18n) =>
  mount(component, {
    props,
    global: { plugins: [i18n], stubs: { ListTable: true } },
  });
const makeI18n = () =>
  createI18n({
    legacy: false,
    locale: 'en',
    messages: { en: enReport, es: esReport },
  });

it.each([
  [AgentTable, 'agents', 'agentMetrics', 'assignee_id'],
  [TeamTable, 'teams', 'teamMetrics', 'team_id'],
])(
  'hands the shared table the whole collection, ordered by open conversations, without search',
  async (component, rowsKey, metricsKey, idKey) => {
    const rows = Array.from({ length: 12 }, (_, index) => ({
      id: index + 1,
      name: `Person ${index + 1}`,
    }));
    const wrapper = mountTable(
      component,
      {
        [rowsKey]: rows,
        [metricsKey]: rows.map(row => ({
          [idKey]: row.id,
          open: row.id,
          unattended: 0,
        })),
      },
      makeI18n()
    );
    const table = wrapper.getComponent(ListTable);
    expect(table.props('rows')).toHaveLength(12);
    expect(table.props('rows')[0].agent).toBe('Person 12');
    expect(table.props('state')).toMatchObject({
      sort: 'open',
      order: '-',
      perPage: 10,
    });
    expect(table.props('searchable')).toBe(false);
    expect(table.props('columns').every(column => column.sortKey)).toBe(true);
    // Zero stays blank for the table; the number is kept for sorting.
    expect(table.props('columns')[2].value({ unattended: 0 })).toBe(null);
    await table.vm.$emit('update:state', {
      ...table.props('state'),
      perPage: 20,
    });
    expect(saved.update).toHaveBeenCalledWith(
      expect.objectContaining({
        [`report_overview_${rowsKey.slice(0, -1)}_table_page_size`]: 20,
      })
    );
    wrapper.unmount();
  }
);

it.each([
  ['Agent', 'Agente', AgentTable, { agents: [], agentMetrics: [] }],
  ['Team', 'Equipo', TeamTable, { teams: [], teamMetrics: [] }],
])(
  'follows the account language when it arrives after mounting (%s)',
  async (english, spanish, component, props) => {
    const i18n = makeI18n();
    const wrapper = mountTable(component, props, i18n);
    const labels = () =>
      wrapper
        .getComponent(ListTable)
        .props('columns')
        .map(column => column.label);
    expect(labels()[0]).toBe(english);
    i18n.global.locale.value = 'es';
    await nextTick();
    expect(labels()).toEqual([spanish, 'Abiertas', 'Desatendidas']);
    wrapper.unmount();
  }
);
