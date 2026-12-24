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
