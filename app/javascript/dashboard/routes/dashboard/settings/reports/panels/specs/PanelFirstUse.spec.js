import { mount, flushPromises } from '@vue/test-utils';
import { computed, reactive } from 'vue';
import { createI18n } from 'vue-i18n';
import Index from '../Index.vue';
import Show from '../Show.vue';
import BarChart from 'shared/components/charts/BarChart.vue';
import en from 'dashboard/i18n/locale/en/report.json';
import es from 'dashboard/i18n/locale/es/report.json';
import API from 'dashboard/api/savedReportPanels';
import PanelConditions from '../components/PanelConditions.vue';
import ConditionRow from 'dashboard/components-next/filter/ConditionRow.vue';

vi.mock(
  'dashboard/routes/dashboard/settings/reports/panels/components/PanelHeader.vue',
  () => ({ default: { template: '<header><slot /></header>' } })
);

const mocks = vi.hoisted(() => ({
  push: vi.fn(),
  route: { params: { id: 1 }, query: {} },
  allowed: true,
  customerAllowed: true,
}));
vi.mock('vue-router', () => ({
  useRoute: () => mocks.route,
  useRouter: () => ({ push: mocks.push }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: (name, params, query) => ({ name, params, query }),
    currentAccount: computed(() => ({
      name: 'Demo',
      reporting_timezone: 'America/Guayaquil',
    })),
    isCloudFeatureEnabled: feature =>
      feature === 'customer_data_export'
        ? mocks.customerAllowed
        : mocks.allowed,
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
  useMapGetter: () => computed(() => []),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: {
    get: vi.fn(),
    show: vi.fn(),
    run: vi.fn(),
    preview: vi.fn(),
    export: vi.fn(),
    create: vi.fn(),
  },
}));

let wrapper;
vi.mock('../Edit.vue', () => ({
  default: {
    name: 'BlockPanelEditor',
    props: { initialReader: { type: Boolean, default: false } },
    template: '<div data-testid="block-reader" />',
  },
}));
const panel = {
  id: 1,
  name: 'Attention',
  date_preset: 'last_7_days',
  reporting_timezone: 'America/Guayaquil',
  filters: [],
  widgets: [],
};
const render = (component, locale = 'es') =>
  mount(component, {
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale,
          fallbackLocale: 'en',
          messages: { en, es },
        }),
      ],
      directives: { tooltip: {} },
      stubs: {
        PanelHeader: { template: '<header><slot /></header>' },
        WootDatePicker: true,
        BarChart: true,
        Spinner: true,
      },
    },
  });

describe('panel first use and export', () => {
  it('opens block panels in their reader without applying legacy temporary overrides', async () => {
    API.show.mockResolvedValueOnce({
      data: {
        ...panel,
        schema_version: 2,
        widgets: [{ id: 'number', type: 'block' }],
      },
    });
    wrapper = render(Show);
    await flushPromises();
    expect(
      wrapper.getComponent({ name: 'BlockPanelEditor' }).props('initialReader')
    ).toBe(true);
    expect(API.run).not.toHaveBeenCalled();
    expect(wrapper.find('[data-testid="export-panel"]').exists()).toBe(false);
  });
  it('shows a permission error without starting a calculation when report access is denied', async () => {
    API.show.mockRejectedValueOnce({ response: { status: 403 } });
    wrapper = render(Show);
    await flushPromises();
    expect(wrapper.text()).toContain(
      'No tienes permiso para ver este informe.'
    );
    expect(API.run).not.toHaveBeenCalled();
  });
  it('does not remove a saved field while choosing a different field in an incomplete temporary row', async () => {
    API.show.mockResolvedValue({ data: { ...panel, schema_version: 2 } });
    wrapper = render(Show);
    await flushPromises();
    const initialCalls = API.run.mock.calls.length;
    await wrapper.get('[data-testid=add-filter]').trigger('click');
    await flushPromises();
    expect(API.run).toHaveBeenCalledTimes(initialCalls);
    const row = wrapper.getComponent(ConditionRow);
    row.vm.$emit('update:attributeKey', 'inbox_id');
    await flushPromises();
    expect(API.run).toHaveBeenCalledTimes(initialCalls);
    row.vm.$emit('update:values', [{ id: 42, name: 'Correo' }]);
    await flushPromises();
    expect(API.run.mock.lastCall[1].overrides.filters).toEqual([
      expect.objectContaining({
        operation: 'set',
        attribute_key: 'inbox_id',
        values: [42],
      }),
    ]);
  });
  it('sends temporary filters through run only and resets them without persisting the panel', async () => {
    API.show.mockResolvedValue({ data: { ...panel, schema_version: 2 } });
    wrapper = render(Show);
    await flushPromises();
    wrapper.getComponent(PanelConditions).vm.$emit('update:modelValue', [
      {
        attribute_key: 'status',
        custom_attribute_type: '',
        filter_operator: 'equal_to',
        values: ['open'],
      },
    ]);
    await flushPromises();
    expect(API.run.mock.lastCall[1]).toEqual({
      overrides: {
        filters: [
          expect.objectContaining({
            operation: 'set',
            attribute_key: 'status',
          }),
        ],
      },
    });
    await wrapper.get('[data-testid=reset-overrides]').trigger('click');
    await flushPromises();
    expect(API.run.mock.lastCall[1]).toEqual({ overrides: { filters: [] } });
    expect(API.create).not.toHaveBeenCalled();
  });
  beforeEach(() => {
    mocks.route = reactive({ params: { id: 1 }, query: {} });
    mocks.allowed = true;
    mocks.customerAllowed = true;
    API.get.mockResolvedValue({ data: [] });
    API.show.mockResolvedValue({ data: { ...panel } });
    API.run.mockResolvedValue({
      data: { widgets: [], since: 1791934800, until: 1792539599 },
    });
    API.preview.mockResolvedValue({ data: { widgets: [] } });
  });
  afterEach(() => {
    wrapper?.unmount();
    vi.restoreAllMocks();
  });

  it.each([
    ['Etc/UTC', '2026-12-04T00:00:00Z'],
    ['Asia/Tokyo', '2026-12-03T15:00:00Z'],
  ])(
    'labels each chart bucket in the panel reporting timezone %s',
    async (reportingTimezone, firstBucket) => {
      API.show.mockResolvedValueOnce({
        data: {
          ...panel,
          reporting_timezone: reportingTimezone,
          widgets: [
            {
              id: 'volume',
              type: 'chart',
              metric: 'conversations_count',
              group_by: 'day',
            },
          ],
        },
      });
      const points = Array.from({ length: 7 }, (_, index) => ({
        timestamp: Date.parse(firstBucket) / 1000 + index * 86400,
        value: index === 6 ? 10 : 0,
      }));
      API.run.mockResolvedValueOnce({
        data: { widgets: [{ id: 'volume', points }] },
      });

      wrapper = render(Show);
      await flushPromises();

      const { categories, series } = wrapper
        .getComponent(BarChart)
        .props('data');
      expect(categories).toEqual([
        '04 dic 2026',
        '05 dic 2026',
        '06 dic 2026',
        '07 dic 2026',
        '08 dic 2026',
        '09 dic 2026',
        '10 dic 2026',
      ]);
      expect(series[0].data).toEqual(points);
    }
  );

  it('opens a contact when a detail table row is clicked on the saved panel', async () => {
    API.show.mockResolvedValueOnce({
      data: {
        ...panel,
        widgets: [
          {
            id: 'contacts',
            type: 'table',
            table_kind: 'contacts',
            columns: ['name'],
          },
        ],
      },
    });
    API.run.mockResolvedValueOnce({
      data: {
        widgets: [
          {
            id: 'contacts',
            columns: ['name'],
            rows: [{ id: 73, name: 'Ana Rojas' }],
          },
        ],
      },
    });
    wrapper = render(Show);
    await flushPromises();

    const cell = wrapper.get('tbody td span');
    expect(cell.text()).toBe('Ana Rojas');
    await cell.trigger('click');
    expect(mocks.push).toHaveBeenLastCalledWith({
      name: 'contacts_edit',
      params: { contactId: 73 },
      query: undefined,
    });
  });

  it('opens an attention example from an empty account without creating a panel', async () => {
    wrapper = render(Index);
    await flushPromises();
    const example = wrapper
      .findAll('button')
      .find(button => button.text() === 'Ver Atención del equipo');
    expect(example).toBeDefined();
    await example.trigger('click');
    expect(mocks.push).toHaveBeenCalledWith({
      name: 'report_panels_template',
      params: { template: 'attention' },
      query: undefined,
    });
    expect(API.create).not.toHaveBeenCalled();
    expect(wrapper.text()).toContain('Crear desde cero');
  });

  it('does not present a list load failure as an empty account and allows retry', async () => {
    API.get.mockRejectedValueOnce(new Error('offline'));
    wrapper = render(Index);
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    expect(wrapper.text()).not.toContain(es.REPORT_PANELS.EMPTY);
    await wrapper.get('[data-testid="retry-list"]').trigger('click');
    await flushPromises();
    expect(API.get).toHaveBeenCalledTimes(2);
  });

  it('requests commercial mappings and cannot open without compatible attributes', async () => {
    wrapper = render(Index);
    await flushPromises();
    const map = wrapper
      .findAll('button')
      .find(button => button.text() === 'Elegir atributos');
    await map.trigger('click');
    expect(wrapper.text()).toContain(
      es.REPORT_PANELS.TEMPLATES.COMMERCIAL.MISSING
    );
    const open = wrapper
      .findAll('button')
      .find(button => button.text() === 'Ver oportunidades');
    expect(open.attributes('disabled')).toBeDefined();
    expect(wrapper.find('select').exists()).toBe(false);
    expect(API.create).not.toHaveBeenCalled();
  });

  it('shows an error for an invalid template instead of inventing a default', async () => {
    mocks.route.params = { template: 'commercial' };
    wrapper = render(Show);
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toContain(
      es.REPORT_PANELS.ERRORS.LOAD
    );
    expect(API.preview).not.toHaveBeenCalled();
  });

  it('keeps the current panel when a previous route finishes loading late', async () => {
    let resolveFirst;
    API.show.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveFirst = resolve;
        })
    );
    API.show.mockResolvedValueOnce({
      data: { ...panel, id: 2, name: 'Second' },
    });
    wrapper = render(Show);
    await flushPromises();
    mocks.route.params.id = 2;
    await flushPromises();
    resolveFirst({ data: { ...panel, name: 'First' } });
    await flushPromises();
    expect(wrapper.get('header').attributes('header-title')).toBe('Second');
    expect(API.run).toHaveBeenCalledTimes(1);
    expect(API.run.mock.lastCall[0]).toBe(2);
  });

  it('uses preview for templates and never requests or persists a fake panel id', async () => {
    mocks.route.params = { template: 'attention' };
    wrapper = render(Show);
    await flushPromises();
    expect(API.preview).toHaveBeenCalledWith(
      expect.objectContaining({
        saved_report_panel: expect.objectContaining({
          date_preset: 'last_7_days',
          widgets: expect.arrayContaining([
            expect.objectContaining({ id: 'w_default_week_conv' }),
          ]),
        }),
      }),
      expect.anything()
    );
    expect(API.show).not.toHaveBeenCalled();
    expect(API.run).not.toHaveBeenCalled();
    expect(API.create).not.toHaveBeenCalled();
    expect(wrapper.find('[data-testid="export-panel"]').exists()).toBe(false);
  });

  it.each(['es', 'en'])(
    'blocks duplicate exports and offers a visible retry after failure (%s)',
    async locale => {
      let fail;
      API.export.mockImplementationOnce(
        () =>
          new Promise((_resolve, reject) => {
            fail = reject;
          })
      );
      wrapper = render(Show, locale);
      await flushPromises();
      const button = wrapper.get('[data-testid="export-panel"]');
      await button.trigger('click');
      await button.trigger('click');
      expect(API.export).toHaveBeenCalledTimes(1);
      expect(wrapper.text()).toContain(
        (locale === 'es' ? es : en).REPORT_PANELS.EXPORT_STATUS.PENDING
      );
      fail(new Error('500'));
      await flushPromises();
      expect(wrapper.get('[role="alert"]').text()).toContain(
        (locale === 'es' ? es : en).REPORT_PANELS.ERRORS.EXPORT
      );
      expect(button.attributes('disabled')).toBeUndefined();
      API.export.mockRejectedValueOnce(new Error('503'));
      await wrapper.get('[data-testid="retry-export"]').trigger('click');
      await flushPromises();
      expect(API.export).toHaveBeenCalledTimes(2);
    }
  );

  it('announces download initiation only after the response arrives', async () => {
    const create = vi.fn(() => 'blob:test');
    const revoke = vi.fn();
    vi.stubGlobal('URL', { createObjectURL: create, revokeObjectURL: revoke });
    const click = vi
      .spyOn(HTMLAnchorElement.prototype, 'click')
      .mockImplementation(() => {});
    API.export.mockResolvedValueOnce({ data: new Blob(['xlsx']) });
    wrapper = render(Show);
    await flushPromises();
    await wrapper.get('[data-testid="export-panel"]').trigger('click');
    await flushPromises();
    expect(click).toHaveBeenCalledOnce();
    expect(wrapper.text()).toContain(es.REPORT_PANELS.EXPORT_STATUS.DOWNLOADED);
    expect(revoke).toHaveBeenCalledWith('blob:test');
    vi.unstubAllGlobals();
  });

  it.each([
    [false, true, false],
    [true, false, true],
  ])(
    'hides export when a required permission is missing',
    async (report, customer, detail) => {
      mocks.allowed = report;
      mocks.customerAllowed = customer;
      API.show.mockResolvedValue({
        data: {
          ...panel,
          widgets: detail
            ? [{ id: 'detail', type: 'table', table_kind: 'contacts' }]
            : [],
        },
      });
      wrapper = render(Show);
      await flushPromises();
      expect(wrapper.find('[data-testid="export-panel"]').exists()).toBe(false);
      expect(API.export).not.toHaveBeenCalled();
    }
  );
});
