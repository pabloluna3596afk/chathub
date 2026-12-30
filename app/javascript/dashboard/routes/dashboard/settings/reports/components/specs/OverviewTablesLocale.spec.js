import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { nextTick, ref } from 'vue';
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

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: ref({}), updateUISettings: vi.fn() }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => ref(key === 'teams/getTeams' ? [] : false),
}));

it.each([
  [AgentTable, 'agents', 'agentMetrics', 'assignee_id'],
  [TeamTable, 'teams', 'teamMetrics', 'team_id'],
])(
  'sorts the whole collection before client pagination and restores the original order',
  async (component, rowsKey, metricsKey, idKey) => {
    const rows = Array.from({ length: 12 }, (_, index) => ({
      id: index + 1,
      name: `Person ${index + 1}`,
    }));
    const wrapper = mount(component, {
      props: {
        [rowsKey]: rows,
        [metricsKey]: rows.map(row => ({
          [idKey]: row.id,
          open: row.id,
          unattended: 0,
        })),
      },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'en',
            messages: { en: enReport },
          }),
        ],
      },
    });
    expect(wrapper.findAll('tbody tr')).toHaveLength(10);
    expect(wrapper.get('tbody tr td').text()).toContain('Person 12');
    const openHeader = wrapper.findAll('thead th')[1];
    await openHeader.get('button').trigger('click');
    expect(openHeader.attributes('aria-sort')).toBe('ascending');
    expect(wrapper.get('tbody tr td').text()).toContain('Person 1');
    expect(wrapper.findAll('tbody tr').at(-1).find('td').text()).toContain(
      'Person 10'
    );
    await openHeader.get('button').trigger('click');
    expect(openHeader.attributes('aria-sort')).toBe('descending');
    expect(wrapper.get('tbody tr td').text()).toContain('Person 12');
    await openHeader.get('button').trigger('click');
    expect(openHeader.attributes('aria-sort')).toBe('none');
    expect(wrapper.get('tbody tr td').text()).toContain('Person 12');
    wrapper.unmount();
  }
);

it.each([
  ['Agent', 'Agente', AgentTable, { agents: [], agentMetrics: [] }],
  ['Team', 'Equipo', TeamTable, { teams: [], teamMetrics: [] }],
])(
  'follows the account language when it arrives after mounting (%s)',
  async (english, spanish, component, props) => {
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: { en: enReport, es: esReport },
    });
    const wrapper = mount(component, { props, global: { plugins: [i18n] } });
    expect(wrapper.text()).toContain(english);
    i18n.global.locale.value = 'es';
    await nextTick();
    expect(wrapper.text()).toContain(`${spanish}Abiertas`);
    expect(wrapper.text()).toContain('10 / página');
    expect(wrapper.text()).not.toContain('Unattended');
    wrapper.unmount();
  }
);
