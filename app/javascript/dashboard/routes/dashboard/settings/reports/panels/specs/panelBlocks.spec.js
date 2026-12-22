import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { nextTick, ref } from 'vue';

import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';
import BlockInspector from '../components/BlockInspector.vue';
import PanelBlockCard from '../components/PanelBlockCard.vue';
import BlockLiveCard from '../components/BlockLiveCard.vue';
import API from 'dashboard/api/savedReportPanels';
import {
  BLOCK_TYPES,
  newBlock,
  missingStep,
  blockTitle,
  blockCalculations,
  blockDates,
  blockGroups,
} from '../panelBlocks';

vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useIntersectionObserver: (_element, callback) => {
    callback([{ isIntersecting: true }]);
    return { stop: vi.fn() };
  },
}));
const contactOwnerEnabled = ref(true);
vi.mock('dashboard/composables/useContactOwner', () => ({
  useContactOwner: () => ({ contactOwnerEnabled }),
}));
beforeEach(() => {
  contactOwnerEnabled.value = true;
});

vi.mock('dashboard/api/savedReportPanels', () => ({
  default: { preview: vi.fn(), run: vi.fn() },
}));
const catalog = {
  sources: {
    conversations: ['conversations_count'],
    contacts: ['writing_contacts'],
  },
  groups: ['day', 'agent'],
  attributes: [
    {
      id: '5',
      label: 'Amount',
      type: 'currency',
      entity: 'conversation',
      operations: ['sum', 'avg'],
    },
  ],
};
const i18n = createI18n({
  legacy: false,
  locale: 'es',
  fallbackLocale: 'en',
  messages: { en, es },
});
const global = {
  plugins: [i18n],
  stubs: { Icon: true, Spinner: true, Dialog: true, Teleport: true },
};
const complete = () => {
  const widget = newBlock('bars');
  Object.assign(widget.block, {
    data_source: 'conversations',
    calculation: 'conversations_count',
    group: 'day',
  });
  return widget;
};

describe('block configuration', () => {
  it('hides owner grouping only for contact datasets when the effective feature is off', async () => {
    contactOwnerEnabled.value = false;
    const widget = complete();
    Object.assign(widget.block, {
      data_source: 'contacts',
      calculation: 'contacts_count',
    });
    const currentCatalog = {
      ...catalog,
      groups: ['day', 'agent', 'channel', 'tag'],
      attributes: [
        {
          id: 'contact-field',
          entity: 'contact',
          operations: ['count'],
          groupable: true,
        },
      ],
    };
    const wrapper = mount(BlockInspector, {
      props: {
        widget,
        catalog: currentCatalog,
        panel: {},
        inboxes: [],
        openStep: 3,
      },
      global,
    });
    expect(blockGroups(currentCatalog, widget.block, false)).toEqual([
      'day',
      'tag',
      'attribute:contact-field',
    ]);
    await wrapper
      .get(`[aria-label="${i18n.global.t('PANEL_BLOCKS.SPLIT_BY')}"]`)
      .trigger('click');
    expect(
      wrapper
        .findAll('button')
        .some(button =>
          button.text().startsWith(i18n.global.t('PANEL_BLOCKS.BY_AGENT'))
        )
    ).toBe(false);
    contactOwnerEnabled.value = true;
    await nextTick();
    expect(
      wrapper
        .findAll('button')
        .some(button =>
          button.text().startsWith(i18n.global.t('PANEL_BLOCKS.BY_AGENT'))
        )
    ).toBe(true);
    contactOwnerEnabled.value = false;
    await nextTick();
    expect(
      wrapper
        .findAll('button')
        .some(button =>
          button.text().startsWith(i18n.global.t('PANEL_BLOCKS.BY_AGENT'))
        )
    ).toBe(false);
    expect(widget.block.group).toBe('day');
    wrapper.unmount();

    expect(
      blockGroups(
        currentCatalog,
        {
          ...widget.block,
          data_source: 'attributes',
          attribute_id: 'contact-field',
        },
        false
      )
    ).not.toContain('agent');
    expect(
      blockGroups(
        currentCatalog,
        {
          ...widget.block,
          calculation: 'writing_contacts',
        },
        false
      )
    ).toContain('agent');
    expect(
      blockGroups(
        currentCatalog,
        {
          ...widget.block,
          data_source: 'conversations',
          calculation: 'conversations_count',
        },
        false
      )
    ).toContain('agent');
  });

  it('offers custom dates from the measured entity and selects a date measure as its own axis', async () => {
    const dateCatalog = {
      ...catalog,
      attributes: [
        ...catalog.attributes,
        {
          id: '6',
          key: 'delivery',
          label: 'Entrega',
          entity: 'conversation',
          type: 'date',
          date_axis: true,
          operations: ['min'],
        },
        {
          id: '7',
          key: 'birthday',
          label: 'Nacimiento',
          entity: 'contact',
          type: 'date',
          date_axis: true,
          operations: ['min'],
        },
      ],
    };
    const widget = complete();
    widget.block.data_source = 'attributes';
    expect(
      blockDates(
        dateCatalog,
        { ...widget.block, attribute_id: '5' },
        i18n.global.t
      ).map(item => item.value)
    ).toEqual(['event', 'ca:delivery']);
    const wrapper = mount(BlockInspector, {
      props: {
        widget,
        catalog: dateCatalog,
        panel: {},
        inboxes: [],
        openStep: 2,
      },
      global,
    });
    await wrapper
      .get(`[aria-label="${i18n.global.t('PANEL_BLOCKS.STEPS.2')}"]`)
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text().includes('Entrega'))
      .trigger('click');
    expect(wrapper.emitted('update:widget').at(-1)[0]).toMatchObject({
      date_basis: 'attribute',
      date_attribute: 'ca:delivery',
    });
  });

  it('renders both boolean group labels without treating false as unassigned', () => {
    const widget = complete();
    widget.block.kind = 'table';
    widget.block.group = 'attribute:8';
    const wrapper = mount(PanelBlockCard, {
      props: {
        widget,
        result: {
          state: 'ready',
          value: 2,
          points: [
            { key: 'false', label: false, value: 1 },
            { key: 'true', label: true, value: 1 },
          ],
        },
      },
      global,
    });
    expect(wrapper.text()).toContain('Sí');
    expect(wrapper.text()).toContain('No');
    expect(wrapper.text()).not.toContain('Sin asignar');
  });
  it('starts all seven types without invented calculations', () => {
    expect(BLOCK_TYPES).toHaveLength(7);
    expect(missingStep(newBlock('text'))).toBeNull();
    expect(missingStep(newBlock('number'))).toBe(1);
    expect(
      blockCalculations(catalog, 'contacts', i18n.global.t).map(
        option => option.value
      )
    ).toEqual(['writing_contacts']);
    expect(
      blockCalculations(catalog, 'attributes', i18n.global.t).map(
        option => option.operation
      )
    ).toEqual(['sum', 'avg']);
  });
  it('skips grouping for a number and preserves the manual title', () => {
    const widget = complete();
    expect(blockTitle(widget, catalog, i18n.global.t)).toContain('por día');
    widget.block.kind = 'number';
    widget.block.group = null;
    expect(missingStep(widget)).toBeNull();
    widget.block.auto_title = false;
    widget.title = 'Ventas del equipo';
    expect(blockTitle(widget, catalog, i18n.global.t)).toBe(
      'Ventas del equipo'
    );
  });
  it('chooses a source from its menu and keeps optional sections mutually exclusive', async () => {
    const wrapper = mount(BlockInspector, {
      props: {
        widget: newBlock('line'),
        catalog,
        panel: { filters: [], date_preset: 'this_month' },
        inboxes: [],
        openStep: 1,
      },
      global,
    });
    expect(wrapper.findAll('[aria-expanded="true"]')).toHaveLength(0);
    await wrapper
      .get(`[aria-label="${i18n.global.t('PANEL_BLOCKS.STEPS.1')}"]`)
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(
        button =>
          button.text() === i18n.global.t('PANEL_BLOCKS.SOURCES.conversations')
      )
      .trigger('click');
    await wrapper.setProps({ openStep: 4 });
    expect(wrapper.findAll('[aria-expanded="true"]')).toHaveLength(1);
    await wrapper
      .findAll('button')
      .find(button => button.text() === i18n.global.t('PANEL_BLOCKS.STEPS.5'))
      .trigger('click');
    expect(wrapper.emitted('update:openStep').at(-1)).toEqual([5]);
    await wrapper.setProps({ openStep: 5 });
    expect(wrapper.findAll('[aria-expanded="true"]')).toHaveLength(1);
    expect(wrapper.find('#block-step-4').exists()).toBe(false);
    expect(wrapper.emitted('update:widget').at(-1)[0].block.data_source).toBe(
      'conversations'
    );
  });
  it('switches visualization without losing the measure or own filters', async () => {
    const widget = complete();
    widget.filter_scope = 'custom';
    widget.filters = [];
    widget.date_preset = 'last_month';
    const wrapper = mount(BlockInspector, {
      props: { widget, catalog, panel: {}, inboxes: [] },
      global,
    });
    await wrapper
      .get(`[aria-label="${i18n.global.t('PANEL_BLOCKS.CARD_TYPE')}"]`)
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Número · Cantidad')
      .trigger('click');
    const changed = wrapper.emitted('update:widget').at(-1)[0];
    expect(changed.block).toMatchObject({
      kind: 'number',
      calculation: 'conversations_count',
      group: 'day',
    });
    expect(changed.date_preset).toBe('last_month');
  });
});

describe('block results', () => {
  it('formats date attributes in the effective account timezone', () => {
    const widget = complete();
    widget.block.kind = 'number';
    const wrapper = mount(PanelBlockCard, {
      props: {
        widget,
        result: {
          state: 'ready',
          unit: 'datetime',
          value: new Date('2026-03-01T02:00:00Z').getTime() / 1000,
          context: {
            timezone: 'America/Guayaquil',
            since: 1797051600,
            until: 1797656399,
          },
        },
      },
      global,
    });
    expect(wrapper.text()).toContain('28 feb 2026');
  });
  it('keeps an empty attribute group distinct from a numeric zero', () => {
    const widget = complete();
    widget.block.kind = 'table';
    const wrapper = mount(PanelBlockCard, {
      props: {
        widget,
        result: {
          state: 'ready',
          value: 4,
          points: [{ label: 'Ana', value: null }],
        },
      },
      global,
    });
    expect(wrapper.find('td:last-child').text()).toBe('Sin datos');
  });

  it('preserves translated block keys while new source strings await Crowdin', () => {
    Object.entries(es.PANEL_BLOCKS).forEach(([key, value]) => {
      expect(en.PANEL_BLOCKS).toHaveProperty(key);
      if (typeof value === 'object')
        Object.keys(value).forEach(child =>
          expect(en.PANEL_BLOCKS[key]).toHaveProperty(child)
        );
    });
  });
  it.each(BLOCK_TYPES.map(type => [type.kind]))(
    'renders %s with a real value',
    kind => {
      const widget = complete();
      widget.block.kind = kind;
      widget.title = 'Atención';
      const wrapper = mount(PanelBlockCard, {
        props: {
          widget,
          result: {
            state: 'ready',
            value: 8,
            unit: 'count',
            points: [{ label: 'Ana', value: 8 }],
          },
        },
        global,
      });
      expect(wrapper.text()).toContain('Atención');
      if (kind !== 'text') expect(wrapper.text()).toContain('8');
    }
  );
  it.each([
    ['empty', 'Sin datos'],
    ['forbidden', 'No tienes acceso'],
    ['error', 'No se pudo calcular'],
  ])('shows %s and retries only on error', async (state, text) => {
    const wrapper = mount(PanelBlockCard, {
      props: { widget: complete(), result: { state } },
      global,
    });
    expect(wrapper.text()).toContain(text);
    if (state === 'error') {
      await wrapper.find('button').trigger('click');
      expect(wrapper.emitted('retry')).toHaveLength(1);
    }
  });
});

describe('independent block requests', () => {
  it('runs a saved block for readers and never sends a definition to preview', async () => {
    vi.useFakeTimers();
    API.run.mockResolvedValue({
      data: { widgets: [{ value: 3, state: 'ready' }] },
    });
    const widget = complete();
    const wrapper = mount(BlockLiveCard, {
      props: {
        widget,
        definition: {
          schema_version: 2,
          timezone: 'UTC',
          filters: [],
          date_preset: 'today',
        },
        catalog,
        savedPanelId: 42,
      },
      global,
    });
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(API.run).toHaveBeenCalledWith(
      42,
      { widget_id: widget.id, overrides: {} },
      expect.objectContaining({ signal: expect.any(AbortSignal) })
    );
    expect(API.preview).not.toHaveBeenCalled();
    wrapper.unmount();
  });
  beforeEach(() => {
    vi.useFakeTimers();
    API.preview.mockReset();
    API.preview.mockResolvedValue({
      data: { widgets: [{ state: 'ready', value: 3, points: [] }] },
    });
  });
  afterEach(() => vi.useRealTimers());
  it('does not query an own-filter block when the panel period changes', async () => {
    const widget = complete();
    Object.assign(widget, {
      filter_scope: 'custom',
      filters: [],
      date_preset: 'last_month',
    });
    const definition = {
      schema_version: 2,
      timezone: 'UTC',
      name: 'Support',
      filters: [],
      date_preset: 'this_month',
      widgets: [widget],
    };
    const wrapper = mount(BlockLiveCard, {
      props: { widget, definition, catalog },
      global,
    });
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(API.preview).toHaveBeenCalledTimes(1);
    await wrapper.setProps({
      definition: { ...definition, date_preset: 'today' },
    });
    await nextTick();
    await vi.advanceTimersByTimeAsync(450);
    expect(API.preview).toHaveBeenCalledTimes(1);
    wrapper.unmount();
  });
  it('refreshes an inherited block when the panel period changes', async () => {
    const widget = complete();
    const definition = {
      schema_version: 2,
      timezone: 'UTC',
      name: 'Support',
      filters: [],
      date_preset: 'this_month',
      widgets: [widget],
    };
    const wrapper = mount(BlockLiveCard, {
      props: { widget, definition, catalog },
      global,
    });
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    await wrapper.setProps({
      definition: { ...definition, date_preset: 'today' },
    });
    await vi.advanceTimersByTimeAsync(450);
    await flushPromises();
    expect(API.preview).toHaveBeenCalledTimes(2);
    expect(API.preview.mock.calls[1][0].saved_report_panel.date_preset).toBe(
      'today'
    );
    wrapper.unmount();
  });
});
