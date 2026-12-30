import { ref, nextTick } from 'vue';
import { mount } from '@vue/test-utils';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';
import ToggleSwitch from 'dashboard/components-next/switch/Switch.vue';
import AutomationTable from '../AutomationTable.vue';

const language = vi.hoisted(() => ({ locale: null, width: null }));

vi.mock('vue-router', () => ({
  useRoute: () => ({ path: '/settings/automation' }),
}));
vi.mock('@vueuse/core', async importOriginal => {
  const actual = await importOriginal();
  const { ref: vueRef } = await import('vue');
  return {
    ...actual,
    useElementSize: () => ({ width: language.width, height: vueRef(1000) }),
  };
});

beforeEach(() => {
  sessionStorage.clear();
  language.width = ref(1440);
});

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    locale: language.locale,
    t: (key, params) => {
      const translations = {
        'AUTOMATION.TIME_WINDOW.SUMMARY_ALL_DAYS': 'Every day',
        'AUTOMATION.TIME_WINDOW.SUMMARY_WEEKDAYS': 'Mon–Fri',
        'AUTOMATION.TIME_WINDOW.SUMMARY_ROW_IN': `Message time: within ${params?.summary}`,
        'AUTOMATION.TIME_WINDOW.SUMMARY_ROW_OUT': `Message time: outside ${params?.summary}`,
      }[key];
      return translations || key;
    },
  }),
}));

describe('AutomationTable', () => {
  beforeEach(() => {
    language.locale = ref('en');
  });
  it.each([
    ['equal_to', 'Message time: within 22:00–06:00 · Mon–Fri'],
    ['not_equal_to', 'Message time: outside 22:00–06:00 · Mon–Fri'],
  ])(
    'shows the %s condition with its correct meaning',
    async (operator, summary) => {
      const wrapper = mount(AutomationTable, {
        props: {
          rows: [
            {
              id: 1,
              active: true,
              name: 'Night shift',
              description: 'Handle night messages',
              created_on: 1795694400,
              conditions: [
                {
                  attribute_key: 'message_time_window',
                  filter_operator: operator,
                  values: ['22:00-06:00|mon,tue,wed,thu,fri'],
                },
              ],
            },
          ],
        },
        global: {
          mocks: {
            $t: (key, params) => {
              if (key === 'AUTOMATION.TIME_WINDOW.SUMMARY_ROW_IN') {
                return `Message time: within ${params.summary}`;
              }
              if (key === 'AUTOMATION.TIME_WINDOW.SUMMARY_ROW_OUT') {
                return `Message time: outside ${params.summary}`;
              }
              return key;
            },
          },
          stubs: {
            BaseTableRow: { template: '<div><slot /></div>' },
            BaseTableCell: { template: '<div><slot /></div>' },
            Button: true,
            ToggleSwitch: true,
          },
        },
      });

      expect(wrapper.text()).toContain(summary);
      expect(wrapper.text()).not.toContain('message_time_window');
      await wrapper
        .getComponent(ToggleSwitch)
        .vm.$emit('update:modelValue', false);
      expect(wrapper.emitted('toggle')[0]).toEqual([
        { id: 1, name: 'Night shift', status: true },
      ]);
      const table = wrapper.getComponent(CompactTable);
      const row = table.props('rows')[0];
      await table.vm.$emit('action', { row, action: 'clone' });
      expect(wrapper.emitted('clone')[0]).toEqual([row]);
      await wrapper.setProps({ loading: { 1: true } });
      expect(
        table
          .props('rowActions')(row)
          .every(action => action.disabled)
      ).toBe(true);
      wrapper.unmount();
    }
  );
});

it('localizes desktop and mobile dates and reacts to language changes', async () => {
  language.locale = ref('es');
  const row = { id: 1, name: 'Demo', created_on: 1798090260 };
  const wrapper = mount(AutomationTable, {
    props: { rows: [row] },
    global: {
      mocks: { $t: key => key },
      stubs: { Button: true, ToggleSwitch: true },
    },
  });
  const table = wrapper.getComponent(CompactTable);
  const dateColumn = () =>
    table.props('columns').find(column => column.key === 'created_on');
  expect(dateColumn().value(row)).toBe('24 dic 2026, 5:31');
  expect(wrapper.text()).toContain('24 dic 2026, 5:31');
  await table.vm.$emit('update:sort', { sort: 'created_on', order: '' });
  language.width.value = 300;
  await nextTick();
  expect(wrapper.get('[data-compact-card]').text()).toContain(
    '24 dic 2026, 5:31'
  );
  language.locale.value = 'en';
  await nextTick();
  expect(dateColumn().value(row)).toBe('Dec 24, 2026, 5:31 AM');
  expect(wrapper.text()).toContain('Dec 24, 2026, 5:31 AM');
  wrapper.unmount();
});
