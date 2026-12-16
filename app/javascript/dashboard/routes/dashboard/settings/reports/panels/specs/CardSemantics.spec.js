import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import BlockFilters from '../components/BlockFilters.vue';
import PanelSelect from '../components/PanelSelect.vue';
import PanelBlockCard from '../components/PanelBlockCard.vue';
import { calculationCatalog } from '../panelCalculations';
import {
  newBlock,
  cardTypeLabel,
  blockCalculations,
  blockGroups,
} from '../panelBlocks';

const i18n = createI18n({
  legacy: false,
  locale: 'es',
  fallbackLocale: 'en',
  messages: { en, es },
});
const global = { plugins: [i18n], stubs: { Icon: true, Teleport: true } };

it('filters individual inbox IDs independently of period and keeps other conditions', async () => {
  const status = {
    attribute_key: 'status',
    filter_operator: 'equal_to',
    values: ['resolved'],
    custom_attribute_type: '',
    query_operator: null,
  };
  const wrapper = mount(BlockFilters, {
    props: {
      modelValue: { date_preset: 'this_month', filters: [status] },
      inboxes: [
        { id: 1, name: 'Ventas norte' },
        { id: 2, name: 'Ventas sur' },
      ],
    },
    global,
  });
  const combo = wrapper.getComponent(ComboBox);
  expect(combo.props()).toMatchObject({
    multiple: true,
    options: [
      { value: 1, label: 'Ventas norte' },
      { value: 2, label: 'Ventas sur' },
    ],
  });
  combo.vm.$emit('update:modelValue', [1, 2]);
  const updated = wrapper.emitted('update:modelValue').at(-1)[0];
  expect(updated).toMatchObject({
    date_preset: 'this_month',
    filters: [status, { attribute_key: 'inbox_id', values: [1, 2] }],
  });
  await wrapper.setProps({ modelValue: updated });
  expect(wrapper.text()).toContain('Ventas norte · Ventas sur');
  wrapper.getComponent(PanelSelect).vm.$emit('update:modelValue', 'last_month');
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toMatchObject({
    date_preset: 'last_month',
    filters: updated.filters,
  });
  combo.vm.$emit('update:modelValue', []);
  expect(wrapper.emitted('update:modelValue').at(-1)[0].filters).toEqual([
    status,
  ]);
  expect(wrapper.find('select').exists()).toBe(false);
});

it('labels money and quantities from the selected measure and display format', () => {
  const catalog = {
    attributes: [
      {
        id: 'amount',
        type: 'currency',
        unit: 'EUR',
        label: 'Importe',
        operations: ['sum', 'count'],
      },
    ],
  };
  const widget = newBlock('number');
  Object.assign(widget.block, {
    data_source: 'attributes',
    attribute_id: 'amount',
    operation: 'sum',
  });
  expect(cardTypeLabel(widget.block, catalog, i18n.global.t)).toBe(
    'Número · Dinero (EUR)'
  );
  expect(
    blockCalculations(catalog, 'attributes', i18n.global.t).map(
      option => option.tag
    )
  ).toEqual(['Dinero (EUR)', 'Cantidad']);
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      catalog,
      result: { state: 'ready', unit: 'EUR', value: 75, trend: null },
    },
    global,
  });
  expect(wrapper.get('[data-testid="card-value-type"]').text()).toBe(
    'Dinero (EUR)'
  );
  expect(wrapper.text()).toContain('€');
  expect(
    cardTypeLabel(
      { ...widget.block, operation: 'count' },
      catalog,
      i18n.global.t
    )
  ).toBe('Número · Cantidad');
  expect(
    cardTypeLabel({ ...widget.block, format: 'number' }, catalog, i18n.global.t)
  ).toBe('Número · Cantidad');
});

it.each(['inbox', 'agent'])(
  'ranks final %s values descending with nulls last and stable identities',
  group => {
    const widget = newBlock('table');
    Object.assign(widget.block, {
      data_source: 'conversations',
      calculation: 'conversations_count',
      group,
    });
    const wrapper = mount(PanelBlockCard, {
      props: {
        widget,
        result: {
          state: 'ready',
          unit: 'count',
          value: 9,
          points: [
            { key: '1', label: 'Igual', value: 2 },
            { key: '2', label: 'Sin base', value: null },
            { key: '3', label: 'Igual', value: 7 },
            { key: '4', label: 'Ajuste', value: -1 },
          ],
        },
      },
      global,
    });
    expect(
      wrapper.findAll('tr').map(row => row.find('td:last-child').text())
    ).toEqual(['7', '2', '-1', 'Sin datos']);
    expect(wrapper.findAll('tr').map(row => row.find('td').text())).toEqual([
      'Igual',
      'Igual',
      'Ajuste',
      'Sin base',
    ]);
  }
);

it('does not offer inbox grouping on a contact population', () => {
  expect(
    blockGroups(
      { groups: ['none', 'inbox', 'agent'], attributes: [] },
      { data_source: 'contacts', calculation: 'contacts_count' },
      false
    )
  ).toEqual(['none']);
});

it('does not offer inbox attribution for metric formulas with contact operands', () => {
  const catalog = calculationCatalog(
    {
      groups: ['none', 'inbox', 'agent'],
      attributes: [],
      metrics: {
        contacts_count: 'contacts',
        conversations_count: 'conversations',
      },
    },
    [
      {
        id: 'ratio',
        scope: 'metric',
        name: 'Ratio',
        expression: {
          operator: 'divide',
          left: { metric: 'conversations_count' },
          right: { metric: 'contacts_count' },
        },
      },
    ]
  );
  expect(
    blockGroups(
      catalog,
      { data_source: 'calculated', calculation: 'ratio' },
      false
    )
  ).toEqual(['none']);
});

it('does not invent a currency for a quantity with a legacy currency format', () => {
  const widget = newBlock('number');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
    format: 'currency',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      result: { state: 'ready', unit: 'count', value: 8, trend: null },
    },
    global,
  });
  expect(wrapper.get('[data-testid="card-value-type"]').text()).toBe(
    'Cantidad'
  );
  expect(wrapper.text()).not.toContain('$');
});
