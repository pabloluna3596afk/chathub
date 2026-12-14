import { computed, defineComponent } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import Edit from '../LegacyPanelEditor.vue';
import Show from '../Show.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import InlineInput from 'dashboard/components-next/inline-input/InlineInput.vue';
import ConditionRow from 'dashboard/components-next/filter/ConditionRow.vue';
import PanelWidgetScope from '../components/PanelWidgetScope.vue';
import PanelConversionReview from '../components/PanelConversionReview.vue';
import SavedReportPanelsAPI from 'dashboard/api/savedReportPanels';
import esReports from 'dashboard/i18n/locale/es/report.json';
import { PREVIEW_DEBOUNCE_MS } from '../panelConstants';

const mocks = vi.hoisted(() => ({
  dispatch: vi.fn(),
  push: vi.fn(),
  replace: vi.fn(),
  alert: vi.fn(),
  conversationAttributes: [],
  deleteOpen: vi.fn(),
  deleteClose: vi.fn(),
  query: {},
}));
vi.mock('../../components/ReportHeader.vue', () => ({
  default: { template: '<header><slot /></header>' },
}));

vi.mock('vue-router', () => ({
  useRoute: () => ({
    params: { id: '42', accountId: '1' },
    query: mocks.query,
  }),
  useRouter: () => ({ push: mocks.push, replace: mocks.replace }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
  useMapGetter: key =>
    computed(() =>
      key === 'attributes/getConversationAttributes'
        ? mocks.conversationAttributes
        : []
    ),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: computed(() => ({
      reporting_timezone: 'America/Guayaquil',
    })),
    accountScopedRoute: (name, params) => ({ name, params }),
    isCloudFeatureEnabled: () => false,
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: mocks.alert }));
vi.mock('dashboard/components-next/filter/provider', () => ({
  useConversationFilterContext: () => ({
    filterTypes: computed(() => [
      {
        attributeKey: 'status',
        value: 'status',
        label: 'Estado',
        filterOperators: [{ value: 'equal_to', label: 'es igual a' }],
      },
    ]),
  }),
}));
vi.mock('dashboard/components-next/filter/operators', () => ({
  useOperators: () => ({
    presenceOperators: computed(() => []),
    getOperatorTypes: () => [],
  }),
}));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: {
    show: vi.fn(),
    capabilities: vi.fn(),
    run: vi.fn(),
    preview: vi.fn(),
    create: vi.fn(),
    update: vi.fn(),
    delete: vi.fn(),
  },
}));

const conditionStub = defineComponent({
  /* eslint-disable vue/no-unused-properties, vue/no-unused-emit-declarations -- models are changed through vm.$emit in these tests */
  props: {
    attributeKey: { type: String, default: '' },
    filterOperator: { type: String, default: '' },
    values: { type: [String, Object, Array], default: () => [] },
    queryOperator: { type: String, default: '' },
  },
  emits: ['update:values', 'update:queryOperator', 'remove'],
  setup(_props, { expose }) {
    expose({ validate: () => true });
  },
  template: '<li />',
  /* eslint-enable vue/no-unused-properties, vue/no-unused-emit-declarations */
});
let wrapper;
const mountEditor = (isNew = true, stubs = {}) =>
  mount(Edit, {
    attachTo: document.body,
    props: { isNew },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'es',
          missingWarn: false,
          fallbackWarn: false,
          messages: { es: esReports },
        }),
      ],
      stubs: {
        Dialog: {
          methods: { open: mocks.deleteOpen, close: mocks.deleteClose },
          template: '<div />',
        },
        ConditionRow: conditionStub,
        PanelWidgetCard: {
          props: ['widget', 'result'],
          template: '<div>{{ result?.value }}</div>',
        },
        ...stubs,
      },
    },
  });
const picker = id =>
  wrapper
    .findAllComponents(ComboBox)
    .find(box => box.attributes('data-testid') === id);

describe('guided panel editor', () => {
  it('keeps legacy logic intact until conversion is accepted and explicitly saved', async () => {
    const legacy = {
      id: 42,
      schema_version: 1,
      lock_version: 0,
      name: 'Support',
      date_preset: 'last_7_days',
      filters: [],
      widgets: [{ id: 'old', type: 'metric', metric: 'conversations_count' }],
    };
    SavedReportPanelsAPI.show.mockResolvedValue({ data: legacy });
    wrapper = mountEditor(false);
    await flushPromises();
    expect(
      wrapper.get('[data-testid="content-tab"]').attributes()
    ).toHaveProperty('inert');
    expect(SavedReportPanelsAPI.update).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    const legacyPreview =
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel;
    expect(legacyPreview).not.toHaveProperty('schema_version');
    expect(legacyPreview).not.toHaveProperty('timezone');
    const definition = {
      ...legacy,
      schema_version: 2,
      timezone: 'America/Guayaquil',
      widgets: [
        {
          ...legacy.widgets[0],
          filter_scope: 'panel',
          date_basis: 'conversation_created',
        },
      ],
    };
    wrapper
      .findComponent(PanelConversionReview)
      .vm.$emit('accept', { definition, lock_version: 0 });
    await flushPromises();
    expect(SavedReportPanelsAPI.update).not.toHaveBeenCalled();
    await wrapper.get('[data-testid="save-panel"]').trigger('click');
    await flushPromises();
    expect(SavedReportPanelsAPI.update).toHaveBeenCalledWith(
      '42',
      expect.objectContaining({
        expected_lock_version: 0,
        saved_report_panel: expect.objectContaining({ schema_version: 2 }),
      })
    );
  });
  it('keeps own drafts when returning to inheritance and serializes only the active mode', async () => {
    wrapper = mountEditor();
    await flushPromises();
    const scope = wrapper.getComponent(PanelWidgetScope);
    scope.vm.$emit('update', { filter_scope: 'custom' });
    await flushPromises();
    scope.vm.$emit('update', {
      filters: [
        {
          attribute_key: 'status',
          custom_attribute_type: '',
          filter_operator: 'equal_to',
          values: ['open'],
        },
      ],
      date_preset: 'last_7_days',
    });
    await flushPromises();
    scope.vm.$emit('update', { filter_scope: 'panel' });
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .widgets[0]
    ).not.toHaveProperty('filters');
    scope.vm.$emit('update', { filter_scope: 'custom' });
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .widgets[0]
    ).toMatchObject({
      filter_scope: 'custom',
      date_preset: 'last_7_days',
      filters: [{ values: ['open'] }],
    });
  });
  it('starts with a measure and keeps a single name and save action', async () => {
    wrapper = mountEditor();
    await flushPromises();
    expect(wrapper.get('h1').text()).toBe('Nuevo panel');
    expect(wrapper.get('[data-testid="panel-name"]').isVisible()).toBe(false);
    await wrapper.get('[data-testid="edit-panel-name"]').trigger('click');
    expect(wrapper.get('[data-testid="panel-name"]').isVisible()).toBe(true);
    expect(wrapper.get('[data-testid="metric-picker"]').isVisible()).toBe(true);
    expect(wrapper.findAll('[data-testid="save-panel"]')).toHaveLength(1);
    await wrapper.get('#tab-filters').trigger('click');
    expect(
      wrapper
        .findAllComponents(InlineInput)
        .filter(input => input.props('label') === 'Nombre')
    ).toHaveLength(1);
    expect(wrapper.find('[data-testid="panel-name"]').isVisible()).toBe(true);
    expect(wrapper.find('[data-testid="scope-summary"]').text()).toContain(
      'America/Guayaquil'
    );
  });

  it('reveals advanced table controls and keeps their values across tabs', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await wrapper.find('[data-testid="type-table"]').trigger('click');
    const config = wrapper.get('[data-testid="config-panel"]');
    expect(config.get('[data-testid="pivot-rows"]').isVisible()).toBe(false);
    const addMeasure = config.get('[data-testid="add-measure"]').element;
    const measures = config.findAll('[data-testid="measure-field"]');
    expect(measures).toHaveLength(2);
    await config.get('[data-testid="advanced-toggle"]').trigger('click');
    expect(config.get('[data-testid="pivot-rows"]').isVisible()).toBe(true);
    expect(config.get('[data-testid="measure-format"]').isVisible()).toBe(true);
    const expandedMeasures = config.findAll('[data-testid="measure-field"]');
    expect(expandedMeasures).toHaveLength(measures.length);
    expandedMeasures.forEach((field, index) => {
      expect(field.element).toBe(measures[index].element);
    });
    expect(config.findAll('[data-testid="add-measure-field"]')).toHaveLength(1);
    expect(config.findAll('[data-testid="add-measure"]')).toHaveLength(1);
    expect(config.get('[data-testid="add-measure"]').element).toBe(addMeasure);
    picker('sort_direction').vm.$emit('update:modelValue', 'asc');
    await wrapper.get('#tab-filters').trigger('click');
    await wrapper.get('#tab-content').trigger('click');
    expect(picker('sort_direction').props('modelValue')).toBe('asc');
  });

  it('shows each detail table control once and keeps preview clicks in the editor', async () => {
    SavedReportPanelsAPI.show.mockResolvedValueOnce({
      data: {
        name: 'Atención semanal',
        date_preset: 'last_7_days',
        reporting_timezone: 'America/Guayaquil',
        filters: [],
        widgets: [
          {
            id: 'contacts',
            type: 'table',
            table_kind: 'contacts',
            columns: ['name', 'email'],
          },
        ],
      },
    });
    SavedReportPanelsAPI.preview.mockResolvedValueOnce({
      data: {
        widgets: [
          {
            id: 'contacts',
            columns: ['name', 'email'],
            rows: [{ id: 73, name: 'Ana Rojas', email: 'ana@example.com' }],
          },
        ],
      },
    });
    wrapper = mountEditor(false, { PanelWidgetCard: false });
    await flushPromises();
    expect(wrapper.findAll('[data-testid="table-group"]')).toHaveLength(1);
    expect(wrapper.findAll('[data-testid="detail-columns"]')).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);

    const row = wrapper.get('[data-testid="selected-preview"] tbody tr');
    expect(row.text()).toContain('Ana Rojas');
    expect(row.classes()).not.toContain('cursor-pointer');
    await row.get('td span').trigger('click');
    expect(mocks.push).not.toHaveBeenCalled();
  });

  it('drags a tile, saves its new size and restores the layout on reload and on the board', async () => {
    let savedPanel = {
      id: 42,
      schema_version: 2,
      timezone: 'America/Guayaquil',
      lock_version: 0,
      name: 'Atención semanal',
      date_preset: 'last_7_days',
      reporting_timezone: 'America/Guayaquil',
      filters: [],
      widgets: [
        {
          id: 'received',
          type: 'metric',
          title: 'Conversaciones recibidas',
          metric: 'conversations_count',
        },
        {
          id: 'resolved',
          type: 'metric',
          title: 'Conversaciones resueltas',
          metric: 'resolutions_count',
        },
      ],
    };
    SavedReportPanelsAPI.show.mockImplementation(async () => ({
      data: JSON.parse(JSON.stringify(savedPanel)),
    }));
    SavedReportPanelsAPI.update.mockImplementationOnce(async (_id, payload) => {
      savedPanel = {
        ...savedPanel,
        ...JSON.parse(JSON.stringify(payload.saved_report_panel)),
      };
      return { data: savedPanel };
    });
    wrapper = mountEditor(false);
    await flushPromises();
    await wrapper.get('#tab-layout').trigger('click');

    const canvas = wrapper.get('[data-testid="layout-canvas"]');
    const received = canvas.get('[data-testid="tile-received"]');
    const resolved = canvas.get('[data-testid="tile-resolved"]');
    vi.spyOn(received.element, 'getBoundingClientRect').mockReturnValue(
      new DOMRect(0, 0, 210, 96)
    );
    vi.spyOn(resolved.element, 'getBoundingClientRect').mockReturnValue(
      new DOMRect(0, 120, 210, 96)
    );
    const transfer = { setData: vi.fn() };
    const drag = (tile, type, clientY) => {
      const event = new MouseEvent(type, {
        bubbles: true,
        cancelable: true,
        clientX: 100,
        clientY,
      });
      Object.defineProperty(event, 'dataTransfer', { value: transfer });
      tile.element.dispatchEvent(event);
    };
    Object.defineProperty(document, 'elementFromPoint', {
      configurable: true,
      value: () => resolved.element,
    });
    try {
      received.get('.drag-handle').element.dispatchEvent(
        new PointerEvent('pointerdown', {
          bubbles: true,
          cancelable: true,
          button: 0,
          pointerType: 'mouse',
          clientX: 10,
          clientY: 12,
        })
      );
      expect(received.element.draggable).toBe(true);
      drag(received, 'dragstart', 12);
      await vi.advanceTimersByTimeAsync(1);
      drag(resolved, 'dragover', 207);
      drag(resolved, 'drop', 207);
      drag(received, 'dragend', 207);
      await flushPromises();
    } finally {
      delete document.elementFromPoint;
    }

    expect(
      canvas.findAll('li').map(tile => tile.attributes('data-testid'))
    ).toEqual(['tile-resolved', 'tile-received']);
    await canvas.get('[data-testid="size-received-lg"]').trigger('click');
    expect(received.classes()).toContain('sm:col-span-3');
    await wrapper.get('[data-testid="save-panel"]').trigger('click');
    await flushPromises();

    expect(SavedReportPanelsAPI.update).toHaveBeenCalledExactlyOnceWith('42', {
      expected_lock_version: 0,
      saved_report_panel: expect.objectContaining({
        widgets: [
          expect.objectContaining({ id: 'resolved' }),
          expect.objectContaining({ id: 'received', size: 'lg' }),
        ],
      }),
    });
    wrapper.unmount();
    wrapper = mountEditor(false);
    await flushPromises();
    await wrapper.get('#tab-layout').trigger('click');
    const reloaded = wrapper.get('[data-testid="layout-canvas"]');
    expect(
      reloaded.findAll('li').map(tile => tile.attributes('data-testid'))
    ).toEqual(['tile-resolved', 'tile-received']);
    expect(
      reloaded
        .get('[data-testid="size-received-lg"]')
        .attributes('aria-pressed')
    ).toBe('true');
    expect(reloaded.get('[data-testid="tile-received"]').classes()).toContain(
      'sm:col-span-3'
    );

    wrapper.unmount();
    SavedReportPanelsAPI.run.mockResolvedValueOnce({
      data: {
        widgets: [
          { id: 'received', value: 78 },
          { id: 'resolved', value: 64 },
        ],
      },
    });
    wrapper = mount(Show, {
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'es',
            messages: { es: esReports },
          }),
        ],
        stubs: { PanelHeader: true, WootDatePicker: true },
      },
    });
    await flushPromises();
    expect(SavedReportPanelsAPI.show).toHaveBeenCalledTimes(3);
    const titles = wrapper.findAll('h3');
    expect(titles.map(title => title.text())).toEqual([
      'Conversaciones resueltas',
      'Conversaciones recibidas',
    ]);
    const [resolvedCard, receivedCard] = titles.map(title =>
      title.element.closest('.rounded-xl')
    );
    expect(resolvedCard.parentElement.classList).toContain('xl:grid-cols-4');
    expect(resolvedCard.classList).toContain('xl:col-span-1');
    expect(receivedCard.classList).toContain('md:col-span-2');
    expect(receivedCard.classList).toContain('xl:col-span-3');
    expect(receivedCard.classList).toContain('md:min-h-[10rem]');
    expect(receivedCard.textContent).toContain('78');
  });

  it('identifies and focuses the missing name when saving', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await wrapper.find('[data-testid="save-panel"]').trigger('click');
    await flushPromises();
    expect(wrapper.get('[data-testid="panel-name"]').isVisible()).toBe(true);
    expect(wrapper.get('#panel-name-error').text()).toBe(
      esReports.REPORT_PANELS.ERRORS.NAME_REQUIRED
    );
    expect(document.activeElement.id).toBe('panel-name');
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
  });

  it('previews each selected card and reports the active scope without saving', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await wrapper.find('[data-testid="add-content"]').trigger('click');
    await wrapper.find('[data-testid="type-chart"]').trigger('click');
    await wrapper.find('[data-testid="add-content"]').trigger('click');
    await wrapper.find('[data-testid="type-table"]').trigger('click');
    expect(
      wrapper
        .find('[data-testid="content-picker"]')
        .findAll('button[aria-pressed]')
    ).toHaveLength(3);
    await wrapper.find('#tab-filters').trigger('click');
    await wrapper.find('[data-testid="add-filter"]').trigger('click');
    wrapper
      .findComponent(ConditionRow)
      .vm.$emit('update:values', { id: 'open', name: 'Abiertas' });
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    const panel =
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel;
    expect(panel.filters).toEqual([
      expect.objectContaining({ attribute_key: 'status', values: ['open'] }),
    ]);
    expect(panel.widgets.map(widget => widget.type)).toEqual([
      'metric',
      'chart',
      'table',
    ]);
    expect(panel.date_preset).toBe('last_30_days');
    await wrapper.get('#tab-content').trigger('click');
    const [metric, chart, table] = panel.widgets;
    expect(wrapper.get('[data-testid="selected-preview"]').text()).toBe('7');
    const tableButton = wrapper.get(`[data-testid="element-${table.id}"]`);
    expect(tableButton.attributes('aria-pressed')).toBe('true');
    const chartButton = wrapper.get(`[data-testid="element-${chart.id}"]`);
    await chartButton.trigger('click');
    expect(chartButton.attributes('aria-pressed')).toBe('true');
    expect(wrapper.get('[data-testid="selected-preview"]').text()).toBe('7');
    const metricButton = wrapper.get(`[data-testid="element-${metric.id}"]`);
    await metricButton.trigger('click');
    expect(metricButton.attributes('aria-pressed')).toBe('true');
    expect(wrapper.get('[data-testid="selected-preview"]').text()).toBe('7');
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
  });

  it('takes an invalid custom range back to its date field from the layout tab', async () => {
    wrapper = mountEditor();
    await flushPromises();
    wrapper
      .findComponent('[data-testid="panel-name"]')
      .vm.$emit('update:modelValue', 'Atención');
    await wrapper.find('#tab-filters').trigger('click');
    picker('date-preset').vm.$emit('update:modelValue', 'custom');
    await flushPromises();
    const dates = wrapper
      .findAllComponents(Input)
      .filter(input => input.props('type') === 'date');
    dates[0].vm.$emit('update:modelValue', '2026-10-08');
    dates[1].vm.$emit('update:modelValue', '2026-10-01');
    await wrapper.get('#tab-layout').trigger('click');
    await wrapper.find('[data-testid="save-panel"]').trigger('click');
    await flushPromises();
    expect(wrapper.find('[data-testid="filters-step"]').isVisible()).toBe(true);
    expect(wrapper.find('[role="alert"]').text()).toBe(
      esReports.REPORT_PANELS.ERRORS.CUSTOM_RANGE_REQUIRED
    );
    expect(document.activeElement).toBe(
      wrapper.find('[data-testid="custom-date-0"] input').element
    );
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
  });

  beforeEach(() => {
    SavedReportPanelsAPI.capabilities.mockResolvedValue({ data: null });
    vi.useFakeTimers();
    mocks.conversationAttributes = [];
    mocks.query = {};
    mocks.dispatch.mockResolvedValue(undefined);
    SavedReportPanelsAPI.preview.mockImplementation(params =>
      Promise.resolve({
        data: {
          widgets: params.saved_report_panel.widgets.map(widget => ({
            id: widget.id,
            value: 7,
          })),
        },
      })
    );
    SavedReportPanelsAPI.create.mockResolvedValue({ data: { id: 99 } });
    SavedReportPanelsAPI.update.mockResolvedValue({});
  });
  afterEach(() => {
    wrapper?.unmount();
    vi.useRealTimers();
  });

  it('customizes the attention template without configuring rows and saves only on request', async () => {
    mocks.query = { template: 'attention' };
    wrapper = mountEditor();
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    const draft =
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel;
    expect(draft.widgets).toHaveLength(4);
    expect(draft.widgets[0].id).toBe('w_default_week_conv');
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
    await wrapper.get('[data-testid="save-panel"]').trigger('click');
    await flushPromises();
    expect(SavedReportPanelsAPI.create).toHaveBeenCalledWith({
      saved_report_panel: draft,
    });
  });

  it('navigates editor tabs, chooses a chart and groups by month with existing menus', async () => {
    wrapper = mountEditor();
    await flushPromises();
    expect(wrapper.get('[data-testid="content-tab"]').isVisible()).toBe(true);
    await wrapper.get('[data-testid="type-chart"]').trigger('click');
    wrapper.get('[data-testid="advanced-options"]').element.open = true;
    picker('chart-group').vm.$emit('update:modelValue', 'month');
    await wrapper.get('#tab-filters').trigger('click');
    expect(wrapper.get('[data-testid="filters-step"]').isVisible()).toBe(true);
    await wrapper.get('#tab-layout').trigger('click');
    expect(wrapper.get('[data-testid="layout-canvas"]').isVisible()).toBe(true);
    expect(wrapper.get('[data-testid="save-panel"]').isVisible()).toBe(true);
    expect(wrapper.find('select').exists()).toBe(false);
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .widgets[0]
    ).toMatchObject({ type: 'chart', group_by: 'month' });
    await wrapper.find('#tab-filters').trigger('click');
    expect(wrapper.find('[data-testid="filters-step"]').isVisible()).toBe(true);
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
  });

  it('debounces changes for 600 ms and previews without requiring a name or saving', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS - 1);
    expect(SavedReportPanelsAPI.preview).not.toHaveBeenCalled();
    picker('metric-picker').vm.$emit('update:modelValue', 'resolutions_count');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(300);
    picker('metric-picker').vm.$emit(
      'update:modelValue',
      'avg_first_response_time'
    );
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(SavedReportPanelsAPI.preview).toHaveBeenCalledTimes(1);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
    ).toMatchObject({
      name: '',
      widgets: [{ metric: 'avg_first_response_time' }],
    });
    expect(wrapper.find('[data-testid="selected-preview"]').text()).toBe('7');
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
    expect(SavedReportPanelsAPI.update).not.toHaveBeenCalled();
  });

  it('waits for valid filters and sends their values while another tab is visible', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await wrapper.find('#tab-filters').trigger('click');
    await wrapper.find('[data-testid="add-filter"]').trigger('click');
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(SavedReportPanelsAPI.preview).not.toHaveBeenCalled();
    wrapper
      .findComponent(ConditionRow)
      .vm.$emit('update:values', { id: 'open', name: 'Open' });
    await wrapper.find('#tab-content').trigger('click');
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .filters[0]
    ).toMatchObject({ attribute_key: 'status', values: ['open'] });
  });

  it('aborts superseded requests and never replaces the newest preview with an old result', async () => {
    let resolveOld;
    SavedReportPanelsAPI.preview.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveOld = resolve;
        })
    );
    wrapper = mountEditor();
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    const oldSignal = SavedReportPanelsAPI.preview.mock.lastCall[1].signal;
    const oldId =
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .widgets[0].id;
    picker('metric-picker').vm.$emit('update:modelValue', 'resolutions_count');
    await flushPromises();
    expect(oldSignal.aborted).toBe(true);
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    resolveOld({ data: { widgets: [{ id: oldId, value: 999 }] } });
    await flushPromises();
    expect(wrapper.find('[data-testid="selected-preview"]').text()).toBe('7');
  });

  it('loads an existing panel before previewing and updates only when the save action is used', async () => {
    let resolvePanel;
    SavedReportPanelsAPI.show.mockImplementation(
      () =>
        new Promise(resolve => {
          resolvePanel = resolve;
        })
    );
    wrapper = mountEditor(false);
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(SavedReportPanelsAPI.preview).not.toHaveBeenCalled();
    resolvePanel({
      data: {
        name: 'Ventas',
        description: '',
        date_preset: 'last_30_days',
        filters: [],
        widgets: [
          {
            id: 'old',
            type: 'chart',
            metric: 'conversations_count',
            group_by: 'week',
          },
        ],
      },
    });
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .widgets[0]
    ).toMatchObject({ id: 'old', group_by: 'week' });
    expect(SavedReportPanelsAPI.update).not.toHaveBeenCalled();
    expect(wrapper.find('[data-testid="save-panel"]').text()).toBe(
      'Actualizar'
    );
    expect(wrapper.findAll('header [data-testid="save-panel"]')).toHaveLength(
      1
    );
    await wrapper.find('[data-testid="save-panel"]').trigger('click');
    await flushPromises();
    expect(SavedReportPanelsAPI.update).toHaveBeenCalledWith(
      '42',
      expect.objectContaining({
        saved_report_panel: expect.objectContaining({ name: 'Ventas' }),
      })
    );
    expect(mocks.push).toHaveBeenCalledWith({
      name: 'report_panels_show',
      params: { id: '42' },
    });
  });

  it('shows preview errors without creating a record and allows retry on the next change', async () => {
    SavedReportPanelsAPI.preview.mockRejectedValueOnce(new Error('offline'));
    wrapper = mountEditor();
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(wrapper.find('[data-testid="live-preview"]').text()).toContain(
      'No se pudo calcular'
    );
    picker('metric-picker').vm.$emit('update:modelValue', 'resolutions_count');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(wrapper.find('[data-testid="selected-preview"]').text()).toBe('7');
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
  });

  it('cancels a queued preview when leaving the editor', async () => {
    wrapper = mountEditor();
    await flushPromises();
    wrapper.unmount();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(SavedReportPanelsAPI.preview).not.toHaveBeenCalled();
    wrapper = null;
  });

  it('previews custom calendar dates in the account timezone and waits when a date is cleared', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await wrapper.find('#tab-filters').trigger('click');
    picker('date-preset').vm.$emit('update:modelValue', 'custom');
    await flushPromises();
    const dates = wrapper
      .findAllComponents(Input)
      .filter(input => input.props('type') === 'date');
    dates[0].vm.$emit('update:modelValue', '2026-10-01');
    dates[1].vm.$emit('update:modelValue', '2026-10-07');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
    ).toMatchObject({
      date_preset: 'custom',
      custom_since: Date.parse('2026-10-01T05:00:00Z') / 1000,
      custom_until: Date.parse('2026-10-08T04:59:59Z') / 1000,
    });
    dates[1].vm.$emit('update:modelValue', '');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(SavedReportPanelsAPI.preview).toHaveBeenCalledTimes(1);
  });

  it('keeps the name required for saving even though it is optional for preview', async () => {
    wrapper = mountEditor();
    await flushPromises();
    await wrapper.find('[data-testid="save-panel"]').trigger('click');
    expect(SavedReportPanelsAPI.create).not.toHaveBeenCalled();
    wrapper
      .findComponent('[data-testid="panel-name"]')
      .vm.$emit('update:modelValue', 'Ventas');
    await flushPromises();
    await wrapper.find('[data-testid="save-panel"]').trigger('click');
    await flushPromises();
    expect(SavedReportPanelsAPI.create).toHaveBeenCalledTimes(1);
  });

  it('preserves the chosen custom measure and totals when grouping a table by another entity', async () => {
    mocks.conversationAttributes = [
      {
        attribute_key: 'importe',
        attribute_display_name: 'Importe',
        attribute_display_type: 'currency',
      },
    ];
    SavedReportPanelsAPI.show.mockResolvedValue({
      data: {
        name: 'Ventas',
        date_preset: 'last_7_days',
        filters: [],
        widgets: [
          {
            id: 'sales',
            type: 'table',
            table_kind: 'pivot',
            columns: ['rank', 'name', 'ca:importe__sum'],
            column_aggregations: { 'ca:importe__sum': 'sum' },
            pivot: { row_attribute: 'agent' },
          },
        ],
      },
    });
    wrapper = mountEditor(false);
    await flushPromises();
    await wrapper.get('[data-testid="advanced-toggle"]').trigger('click');
    wrapper
      .findAllComponents(ComboBox)
      .find(box => box.attributes('data-testid') === 'pivot-rows')
      .vm.$emit('update:modelValue', 'team');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
    expect(
      SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
        .widgets[0]
    ).toMatchObject({
      table_kind: 'pivot',
      pivot: { row_attribute: 'team' },
      columns: ['rank', 'name', 'ca:importe__sum'],
      column_aggregations: { 'ca:importe__sum': 'sum' },
    });
    expect(SavedReportPanelsAPI.update).not.toHaveBeenCalled();
  });

  it.each([
    { row_attribute: 'created_at', row_granularity: 'month' },
    { row_attribute: 'ca:importe' },
  ])(
    'reopens, previews and saves rows without crossed columns: %o',
    async pivot => {
      mocks.conversationAttributes = [
        {
          attribute_key: 'importe',
          attribute_display_name: 'Importe',
          attribute_display_type: 'currency',
        },
      ];
      const widget = {
        id: 'dynamic',
        type: 'table',
        table_kind: 'pivot',
        columns: ['rank', 'name', 'ca:importe__sum'],
        pivot: {
          ...pivot,
          column_attribute: '',
          column_values: [],
          show_row_totals: true,
        },
        sort: { column: 'ca:importe__sum', direction: 'asc' },
        top_n: { limit: 10, column: 'ca:importe__sum', include_others: true },
        measure_display: { 'ca:importe__sum': 'column_percent' },
        column_formats: { 'ca:importe__sum': { type: 'percent', decimals: 1 } },
        column_aggregations: { 'ca:importe__sum': 'sum' },
      };
      SavedReportPanelsAPI.show.mockResolvedValue({
        data: {
          name: 'Dynamic',
          schema_version: 2,
          timezone: 'America/Guayaquil',
          lock_version: 0,
          date_preset: 'last_7_days',
          filters: [],
          widgets: [widget],
        },
      });
      wrapper = mountEditor(false);
      await flushPromises();
      await vi.advanceTimersByTimeAsync(PREVIEW_DEBOUNCE_MS);
      const previewWidget =
        SavedReportPanelsAPI.preview.mock.lastCall[0].saved_report_panel
          .widgets[0];
      expect(previewWidget).toMatchObject(widget);
      await wrapper.find('[data-testid="save-panel"]').trigger('click');
      await flushPromises();
      expect(
        SavedReportPanelsAPI.update.mock.lastCall[1].saved_report_panel
          .widgets[0]
      ).toMatchObject(widget);
    }
  );
  it('confirms panel destruction, suppresses duplicates and retains the editor on failure', async () => {
    SavedReportPanelsAPI.show.mockResolvedValue({
      data: {
        name: 'Ventas',
        date_preset: 'last_7_days',
        filters: [],
        widgets: [{ id: 'count', type: 'kpi', metric: 'conversations_count' }],
      },
    });
    wrapper = mountEditor(false);
    await flushPromises();
    await wrapper.find('[data-testid="delete-panel"]').trigger('click');
    expect(mocks.deleteOpen).toHaveBeenCalledOnce();
    expect(SavedReportPanelsAPI.delete).not.toHaveBeenCalled();
    wrapper.findComponent(Dialog).vm.$emit('close');
    expect(SavedReportPanelsAPI.delete).not.toHaveBeenCalled();
    let reject;
    SavedReportPanelsAPI.delete.mockImplementationOnce(
      () =>
        new Promise((_resolve, rejectRequest) => {
          reject = rejectRequest;
        })
    );
    const first = wrapper.vm.destroyPanel();
    await wrapper.vm.$nextTick();
    expect(
      wrapper.get('[data-testid="save-panel"]').attributes('disabled')
    ).toBeDefined();
    await wrapper.vm.save();
    await wrapper.vm.destroyPanel();
    expect(SavedReportPanelsAPI.update).not.toHaveBeenCalled();
    expect(SavedReportPanelsAPI.delete).toHaveBeenCalledExactlyOnceWith('42');
    reject(new Error('Network error'));
    await first;
    expect(mocks.deleteClose).not.toHaveBeenCalled();
    expect(mocks.push).not.toHaveBeenCalled();
    SavedReportPanelsAPI.delete.mockResolvedValue(undefined);
    await wrapper.vm.destroyPanel();
    expect(mocks.deleteClose).toHaveBeenCalledOnce();
    expect(mocks.push).toHaveBeenCalledWith({
      name: 'report_panels_index',
      params: undefined,
    });
  });
  it('blocks repeated saves and cancel while the create request is pending', async () => {
    wrapper = mountEditor();
    await flushPromises();
    wrapper.vm.form.name = 'Ventas';
    let resolve;
    SavedReportPanelsAPI.create.mockImplementationOnce(
      () =>
        new Promise(finish => {
          resolve = finish;
        })
    );
    const first = wrapper.vm.save();
    await wrapper.vm.save();
    wrapper.vm.cancelEdit();
    expect(SavedReportPanelsAPI.create).toHaveBeenCalledOnce();
    expect(mocks.push).not.toHaveBeenCalled();
    expect(mocks.replace).not.toHaveBeenCalled();
    resolve({ data: { id: 99 } });
    await first;
    expect(mocks.replace).toHaveBeenCalledWith({
      name: 'report_panels_show',
      params: { id: 99 },
    });
  });
});
