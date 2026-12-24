import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';
import workspaceEn from 'dashboard/i18n/locale/en/panelWorkspace.json';
import inboxEs from 'dashboard/i18n/locale/es/inboxMgmt.json';
import workspaceEs from 'dashboard/i18n/locale/es/panelWorkspace.json';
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
  expect(wrapper.get('[data-testid="primary-value"]').text()).toContain('EUR');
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
  async group => {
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
      wrapper
        .findAll('[data-testid="panel-list-row"]')
        .map(row => row.find('.tabular-nums').text())
    ).toEqual(['7', '2', '-1', 'Sin datos']);
    expect(
      wrapper
        .findAll('[data-testid="panel-list-row"]')
        .map(row => row.find('[data-list-label]').text())
    ).toEqual(['Igual', 'Igual', 'Ajuste', 'Sin base']);
    await wrapper.setProps({
      widget: { ...widget, block: { ...widget.block, kind: 'bars' } },
    });
    expect(
      wrapper
        .get('[data-testid="comparison-bars"]')
        .findAll('[data-testid="panel-list-row"]')
        .map(row => row.get('.tabular-nums').text())
    ).toEqual(['7', '2', '-1', 'Sin datos']);
    expect(
      wrapper
        .findAll('[data-testid="panel-list-row"]')
        .at(-1)
        .find('svg')
        .exists()
    ).toBe(false);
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

it('keeps a saved ratio unitless and uses the server aggregate independently of group ratios', async () => {
  const widget = newBlock('table');
  Object.assign(widget.block, {
    data_source: 'calculated',
    calculation: 'ratio',
    group: 'inbox',
    decimals: 2,
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      catalog: {
        calculations: [
          { id: 'ratio', unit: 'number', expression: { operator: 'divide' } },
        ],
      },
      result: {
        state: 'ready',
        unit: 'number',
        value: 0.75,
        points: [
          { key: '1', label: 'North', value: 0.5 },
          { key: '2', label: 'South', value: 1 },
        ],
      },
    },
    global,
  });
  expect(wrapper.get('[data-testid="card-value-type"]').text()).toBe(
    'Razón (sin unidad)'
  );
  expect(wrapper.text()).toContain('Resultado general: 0,75');
  expect(wrapper.text()).not.toContain('%');
  await wrapper.setProps({
    widget: {
      ...widget,
      block: {
        ...widget.block,
        data_source: 'conversations',
        calculation: 'resolved_percent',
      },
    },
    result: { state: 'ready', unit: 'percent', value: 75, points: [] },
  });
  expect(wrapper.text()).toContain('75,00 %');
  expect(wrapper.text()).not.toContain('Average:');
});

it('distinguishes zero, no data, no base, configuration, error and access states', async () => {
  const widget = newBlock('number');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
  });
  const wrapper = mount(PanelBlockCard, {
    props: { widget, result: { state: 'ready', unit: 'count', value: 0 } },
    global,
  });
  expect(wrapper.get('[data-testid="primary-value"]').text()).toBe('0');
  await wrapper.setProps({ result: { state: 'error' } });
  await wrapper.get('button').trigger('click');
  expect(wrapper.emitted('retry')).toHaveLength(1);
  await wrapper.setProps({ widget: newBlock('number'), result: null });
  expect(wrapper.text()).toContain(i18n.global.t('PANEL_BLOCKS.MISSING.1'));
  expect(wrapper.find('[role="status"]').exists()).toBe(false);
});

it.each(['empty', 'no_base', 'forbidden'])(
  'does not display zero or a retry action for %s',
  state => {
    const widget = newBlock('number');
    Object.assign(widget, {
      filter_scope: 'custom',
      date_preset: 'this_month',
    });
    Object.assign(widget.block, {
      data_source: 'conversations',
      calculation: 'conversations_count',
    });
    const wrapper = mount(PanelBlockCard, {
      props: { widget, result: { state } },
      global,
    });
    expect(wrapper.find('[data-testid="primary-value"]').exists()).toBe(false);
    expect(wrapper.find('button').exists()).toBe(false);
    expect(wrapper.text()).toContain(i18n.global.t('PANEL_BLOCKS.OWN_SCOPE'));
    expect(wrapper.text()).not.toContain(i18n.global.t('PANEL_BLOCKS.ALL'));
    expect(wrapper.find('[data-testid="card-value-type"]').exists()).toBe(
      false
    );
  }
);

it('shows own context in reader cards and keeps common context at panel level', async () => {
  const widget = newBlock('number');
  Object.assign(widget, { filter_scope: 'custom', date_preset: 'last_7_days' });
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      result: {
        state: 'ready',
        unit: 'count',
        value: 2,
        context: {
          date_preset: 'last_7_days',
          since: 1797051600,
          until: 1797656399,
          timezone: 'America/Guayaquil',
          display_values: { 'conversation:inbox_id': ['North', 'South'] },
        },
      },
    },
    global,
  });
  expect(wrapper.text()).toContain('Últimos 7 días');
  expect(wrapper.text()).toContain('North, South');
  expect(wrapper.get('[data-testid="effective-date-range"]').text()).toContain(
    'America/Guayaquil'
  );
  await wrapper.setProps({ widget: { ...widget, filter_scope: 'panel' } });
  expect(wrapper.find('[data-testid="effective-date-range"]').exists()).toBe(
    false
  );
  expect(wrapper.text()).not.toContain(
    i18n.global.t('PANEL_BLOCKS.GENERAL_FILTER')
  );
  expect(wrapper.get('[data-testid="card-value-type"]').text()).toBe(
    i18n.global.t('PANEL_BLOCKS.QUANTITY_VALUE')
  );
});

it('uses absolute comparison words and semantic colors while keeping a zero-baseline mini-chart', async () => {
  const widget = newBlock('number');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'resolved_count',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      period: 'today',
      result: {
        state: 'ready',
        unit: 'count',
        value: 12,
        previous_value: 18,
        difference: -6,
        series: [{ value: 18 }, { value: 12 }],
      },
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...en, ...workspaceEn } },
        }),
      ],
      stubs: { Icon: true },
    },
  });
  expect(wrapper.text()).toContain('6 less than yesterday');
  expect(wrapper.find('.text-n-ruby-11').exists()).toBe(true);
  await wrapper.setProps({
    result: {
      state: 'ready',
      unit: 'count',
      value: 1,
      previous_value: 0,
      difference: 1,
      series: [{ value: 0 }, { value: 1 }],
    },
  });
  expect(wrapper.text()).toContain('1 more than yesterday');
  expect(wrapper.find('.text-n-teal-11').exists()).toBe(true);
  expect(wrapper.find('polyline').exists()).toBe(true);
  await wrapper.setProps({
    widget: {
      ...widget,
      block: { ...widget.block, calculation: 'resolved_percent' },
    },
    result: { state: 'ready', unit: 'percent', value: 73.4, difference: -0.08 },
  });
  expect(wrapper.text()).toContain('0.1 points less · yesterday');
  wrapper.unmount();
});

it('uses Spanish comparison words, decimal commas and dates without English fallbacks', () => {
  const widget = newBlock('number');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'resolved_percent',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      period: 'last_7_days',
      result: {
        state: 'ready',
        unit: 'percent',
        value: 73.4,
        difference: -0.08,
      },
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'es',
          messages: { es: { ...es, ...workspaceEs } },
        }),
      ],
      stubs: { Icon: true },
    },
  });
  expect(
    wrapper.get('[data-testid="period-comparison"]').text().replace(/\s+/g, ' ')
  ).toBe('0,1 puntos menos · 7 d\u00edas previos');
  wrapper.unmount();
});

it('leaves a visible gap in a line on the date that has no value', () => {
  const widget = newBlock('line');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'resolved_percent',
    group: 'day',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      result: {
        state: 'ready',
        unit: 'percent',
        value: 50,
        points: [
          { key: '1', label: '2026-12-01', value: 100 },
          { key: '2', label: '2026-12-02', value: null },
          { key: '3', label: '2026-12-03', value: 50 },
        ],
      },
    },
    global,
  });
  expect(
    wrapper.findAll('polyline').map(item => item.attributes('points'))
  ).toEqual(['0,15 0,15', '400,85 400,85']);
});

it('explains why a card with too many records has no figure', () => {
  const widget = newBlock('number');
  Object.assign(widget.block, {
    data_source: 'messages',
    calculation: 'incoming_messages_count',
  });
  const wrapper = mount(PanelBlockCard, {
    props: { widget, result: { state: 'error', error: 'too_many_records' } },
    global: {
      ...global,
      plugins: [
        createI18n({
          legacy: false,
          locale: 'es',
          messages: { es: { ...es, ...workspaceEs } },
        }),
      ],
    },
  });
  expect(wrapper.get('[role="alert"]').text()).toContain('demasiados datos');
});

it('keeps the English texts free of the Spanish ones', () => {
  const same = [];
  const compare = (left, right, path) =>
    Object.entries(left).forEach(([key, value]) => {
      if (typeof value === 'object')
        compare(value, right[key], `${path}.${key}`);
      else if (value === right[key]) same.push(`${path}.${key}`);
    });
  ['REPORT_PANELS', 'PANEL_BLOCKS', 'PANEL_CALCULATIONS'].forEach(section =>
    compare(en[section], es[section], section)
  );
  expect(same.sort()).toEqual([
    'PANEL_BLOCKS.AGGREGATE',
    'PANEL_BLOCKS.COLOR',
    'PANEL_BLOCKS.NO',
    'PANEL_BLOCKS.TOTAL',
  ]);
});

it('names channels in Spanish with the icons of the menu', () => {
  const widget = newBlock('table');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
    group: 'channel',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      result: {
        state: 'ready',
        unit: 'count',
        value: 10,
        points: [
          'Channel::WebWidget',
          'Channel::TwilioSms',
          'Channel::Telegram',
          'Gmail',
          null,
        ].map((label, index) => ({
          key: JSON.stringify(label),
          label,
          value: 5 - index,
        })),
      },
    },
    global: {
      stubs: { Icon: true, Teleport: true },
      plugins: [
        createI18n({
          legacy: false,
          locale: 'es',
          messages: { es: { ...es, ...workspaceEs, ...inboxEs } },
        }),
      ],
    },
  });
  expect(wrapper.findAll('[data-list-label]').map(item => item.text())).toEqual(
    ['Sitio web', 'Twilio SMS', 'Telegram', 'Gmail', 'Sin asignar']
  );
  expect(
    wrapper
      .findAllComponents({ name: 'ChannelIcon' })
      .map(item => item.props('inbox'))
  ).toEqual([
    { channel_type: 'Channel::WebWidget', provider: undefined },
    { channel_type: 'Channel::TwilioSms', provider: undefined },
    { channel_type: 'Channel::Telegram', provider: undefined },
    { channel_type: 'Channel::Email', provider: 'google' },
  ]);
});

it('keeps bars narrow and centred on their date when there are few of them', () => {
  const widget = newBlock('bars');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
    group: 'day',
  });
  const bars = count =>
    mount(PanelBlockCard, {
      props: {
        widget,
        result: {
          state: 'ready',
          unit: 'count',
          value: count,
          points: Array.from({ length: count }, (_, index) => ({
            key: String(index),
            label: '2026-12-01',
            value: 1,
          })),
        },
      },
      global,
    }).findAll('rect');
  expect(bars(1)[0].attributes()).toMatchObject({ x: '46%', width: '8%' });
  expect(bars(2)[1].attributes()).toMatchObject({ x: '71%', width: '8%' });
  expect(parseFloat(bars(20)[0].attributes('width'))).toBeCloseTo(4.2);
});

it('shows in the donut legend the colour of every segment', () => {
  const widget = newBlock('donut');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
    group: 'agent',
  });
  const wrapper = mount(PanelBlockCard, {
    props: {
      widget,
      result: {
        value: 15,
        points: ['Ana', 'Luis', 'Eva', 'Juan', 'Sol'].map((label, index) => ({
          key: label,
          label,
          value: index + 1,
        })),
      },
    },
    global,
  });
  const swatches = wrapper.findAll('[data-testid="donut-swatch"]');
  const looks = swatches.map(swatch => swatch.classes().sort().join(' '));
  expect(swatches).toHaveLength(5);
  expect(new Set(looks).size).toBe(5);
});
