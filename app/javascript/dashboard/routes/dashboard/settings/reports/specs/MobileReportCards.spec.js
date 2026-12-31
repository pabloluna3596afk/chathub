import { defineComponent, h, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import reportMessages from 'dashboard/i18n/locale/en/report.json';
import settingsMessages from 'dashboard/i18n/locale/en/settings.json';
import slaMessages from 'dashboard/i18n/locale/en/sla.json';
import AgentTable from '../components/overview/AgentTable.vue';
import TeamTable from '../components/overview/TeamTable.vue';
import SummaryReports from '../components/SummaryReports.vue';
import CsatTable from '../components/CsatTable.vue';
import SLATable from '../components/SLA/SLATable.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import PanelsIndex from '../panels/Index.vue';
import CompactTable from 'dashboard/components-next/compact-table/CompactTable.vue';

const reportState = vi.hoisted(() => ({
  rows: [],
  metrics: [],
  csatResponses: [],
  csatMetrics: { totalResponseCount: 1 },
  panelRows: [],
  panelGet: vi.fn(),
  push: vi.fn(),
}));

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: { value: {} },
    updateUISettings: vi.fn(),
  }),
}));
vi.mock('@amplitude/analytics-browser', () => ({}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => {
    const getter = Array.isArray(key) ? key[0] : key;
    if (getter === 'csat/getCSATResponses')
      return ref(reportState.csatResponses);
    if (getter === 'csat/getMetrics') return ref(reportState.csatMetrics);
    if (getter === 'csat/getUIFlags') return ref({ isFetching: false });
    if (getter === 'summaryReports/getUIFlags') return ref({});
    if (getter === 'rows') return ref(reportState.rows);
    if (getter === 'metrics') return ref(reportState.metrics);
    return ref([]);
  },
  useStore: () => ({ dispatch: vi.fn().mockResolvedValue(undefined) }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    isCloudFeatureEnabled: () => false,
    isOnChatwootCloud: { value: false },
    currentAccount: { value: { name: 'InboxHub' } },
    accountScopedRoute: (name, params) => ({ name, params }),
  }),
}));
vi.mock('shared/composables/useLocale', () => ({
  useLocale: () => ({ resolvedLocale: ref('en') }),
}));
vi.mock('dashboard/api/savedReportPanels', () => ({
  default: { get: (...args) => reportState.panelGet(...args), update: vi.fn() },
}));
vi.mock('vue-router', async importOriginal => {
  const actual = await importOriginal();
  return {
    ...actual,
    useRoute: () => ({ path: '/app/accounts/1/reports/panels' }),
    useRouter: () => ({ push: reportState.push }),
  };
});

const CardStub = defineComponent({
  inheritAttrs: false,
  template:
    '<article class="report-card"><h3><slot name="title">{{ $attrs.title }}</slot></h3><p>{{ $attrs.subtitle }}</p><div><slot name="chips" /></div><slot name="after" /></article>',
});
const ChipStub = defineComponent({ template: '<span><slot /></span>' });
const ComboBoxStub = defineComponent({
  name: 'ComboBox',
  props: {
    options: { type: Array, default: () => [] },
    modelValue: { type: String, default: '' },
    ariaLabel: { type: String, default: '' },
  },
  emits: ['update:modelValue'],
  setup(props, { emit }) {
    return () =>
      h('div', [
        h('button', { 'aria-label': props.ariaLabel }, props.modelValue),
        ...props.options.map(option =>
          h(
            'button',
            { onClick: () => emit('update:modelValue', option.value) },
            option.label
          )
        ),
      ]);
  },
});
const i18n = createI18n({
  legacy: false,
  locale: 'en',
  fallbackLocale: 'en',
  messages: {
    en: {
      ...reportMessages,
      ...settingsMessages,
      ...slaMessages,
      CONVERSATION: { HEADER: { MORE_ACTIONS: 'More actions' } },
      SETTINGS: {
        SORT_BY: 'Sort by',
      },
      COMPONENTS: {
        SHOW_MORE_BLOCK: { SHOW_MORE: 'Show more', SHOW_LESS: 'Show less' },
      },
      REPORT_PANELS: {
        HEADER: 'Reports',
        DESCRIPTION: 'Saved reports',
        CREATE: 'Create report',
        EMPTY: 'No reports',
        FAVORITE: 'Favorite',
        EDIT: 'Edit',
        OPEN: 'Open',
        LOADING: 'Loading',
        DATE_PRESETS: { LAST_7_DAYS: 'Last 7 days' },
        LIST: {
          SCOPE_HINT: 'Report scope',
          COLUMNS: {
            NAME: 'Name',
            PERIOD: 'Period',
            WIDGETS: 'Widgets',
            FILTERS: 'Filters',
            UPDATED: 'Updated',
            ACTIONS: 'Actions',
          },
        },
        ERRORS: { LOAD: 'Load failed', SAVE: 'Save failed' },
      },
      SUMMARY_REPORTS: { ...reportMessages.SUMMARY_REPORTS },
    },
  },
});
const stubs = {
  ListCard: CardStub,
  InfoChip: ChipStub,
  ComboBox: ComboBoxStub,
  Table: true,
  Pagination: true,
  Avatar: true,
  Spinner: true,
  EmptyState: true,
  OverviewReportFilters: true,
  SummaryReportLink: {
    props: ['row'],
    template: '<a>{{ row.original.name }}</a>',
  },
  ReportHeader: true,
  Button: true,
  CsatExpandedRow: true,
  CsatEmptyState: true,
  ShowMore: { props: ['text'], template: '<span>{{ text }}</span>' },
  UserAvatarWithName: true,
  TableFooter: true,
  TableHeaderCell: true,
  SLAReportItem: true,
  CardLabels: true,
  SLAViewDetails: true,
  'router-link': { template: '<a><slot /></a>' },
};
const mountReport = (component, props = {}, stubOverrides = {}) =>
  mount(component, {
    props,
    global: {
      plugins: [i18n],
      stubs: { ...stubs, ...stubOverrides },
      mocks: {
        $t: key => key,
        $route: { params: { accountId: 1 }, query: {} },
      },
    },
  });

beforeEach(() => sessionStorage.clear());

describe('report table mobile cards preserve the rendered metrics', () => {
  beforeEach(() => {
    reportState.rows = [];
    reportState.metrics = [];
    reportState.csatResponses = [];
    reportState.panelRows = [];
    vi.clearAllMocks();
  });

  it('gives the live agent and team panels the shared table with the same counts', () => {
    const agents = mountReport(
      AgentTable,
      {
        agents: [{ id: 1, name: 'Ana García', email: 'ana@example.com' }],
        agentMetrics: [{ assignee_id: 1, open: 12, unattended: 3 }],
      },
      { ListTable: true }
    );
    expect(agents.getComponent(ListTable).props('rows')[0]).toMatchObject({
      agent: 'Ana García',
      email: 'ana@example.com',
      open: 12,
      unattended: 3,
    });

    const teams = mountReport(
      TeamTable,
      {
        teams: [{ id: 2, name: 'Soporte' }],
        teamMetrics: [{ team_id: 2, open: 8, unattended: 2 }],
      },
      { ListTable: true }
    );
    expect(teams.getComponent(ListTable).props('rows')[0]).toMatchObject({
      agent: 'Soporte',
      open: 8,
      unattended: 2,
    });
  });

  it('renders all summary metrics in their existing formatted units and keeps the report link', async () => {
    reportState.rows = [
      { id: 3, name: 'Zulu' },
      { id: 4, name: 'Alpha' },
    ];
    reportState.metrics = [
      {
        id: 3,
        conversationsCount: 12,
        avgFirstResponseTime: 60,
        avgResolutionTime: 120,
        avgReplyTime: 30,
        resolvedConversationsCount: 5,
      },
      {
        id: 4,
        conversationsCount: 8,
        avgFirstResponseTime: 30,
        avgResolutionTime: 60,
        avgReplyTime: 10,
        resolvedConversationsCount: 2,
      },
    ];
    const wrapper = mountReport(
      SummaryReports,
      {
        type: 'inbox',
        getterKey: 'rows',
        summaryKey: 'metrics',
        actionKey: 'fetchSummary',
        fetchItemsKey: 'fetchRows',
      },
      { ListTable: true }
    );
    await flushPromises();
    const table = wrapper.findComponent(ListTable);
    const [first, second] = table.props('rows');
    expect(first).toMatchObject({
      name: 'Zulu',
      conversationsCountDisplay: '12',
      resolutionsCountDisplay: '5',
      avgFirstResponseTimeDisplay: '1 Min',
      avgResolutionTimeDisplay: '2 Min',
      avgReplyTimeDisplay: '30 Sec',
      rank: 1,
    });
    expect(second).toMatchObject({ name: 'Alpha', rank: 2 });
    // Same default order as before: most conversations first.
    expect(table.props('state')).toMatchObject({
      sort: 'conversationsCount',
      order: '-',
    });
    const columns = table.props('columns');
    expect(columns.map(column => column.key)).toEqual([
      'name',
      'rank',
      'conversationsCount',
      'sharePercent',
      'avgFirstResponseTime',
      'avgResolutionTime',
      'avgReplyTime',
      'resolutionsCount',
    ]);
    expect(columns.every(column => column.sortKey)).toBe(true);
    expect(columns.slice(1).every(column => column.help)).toBe(true);
    expect(columns[2].sortValue(first)).toBe(12);
  });

  it('gives the CSAT list the shared table with the server count and rows', () => {
    reportState.csatResponses = [
      {
        id: 7,
        contact: { name: 'Luis' },
        assigned_agent: { name: 'Ana' },
        rating: 5,
        feedback_message: 'Muy bien',
        conversation_id: 22,
        created_at: Math.floor(Date.now() / 1000),
      },
    ];
    const wrapper = mountReport(CsatTable, {}, { ListTable: true });
    const table = wrapper.getComponent(ListTable);
    expect(table.props('serverSide')).toBe(true);
    expect(table.props('total')).toBe(1);
    expect(table.props('rows')[0]).toMatchObject({
      contact: { name: 'Luis' },
      feedbackText: 'Muy bien',
      conversationId: 22,
    });
    expect(table.props('rows')[0].assignedAgent.name).toBe('Ana');
    // Notes are only offered where the feature or the paywall applies.
    expect(table.attributes('expandable')).toBe('false');
  });

  it('gives the SLA list the shared table with the server count and page', async () => {
    const wrapper = mountReport(
      SLATable,
      {
        totalCount: 60,
        currentPage: 2,
        slaReports: [
          {
            applied_sla: { id: 5, sla_name: 'Priority' },
            conversation: {
              id: 44,
              contact: { name: 'Nora' },
              assignee: { name: 'Ana' },
              labels: 'urgent, billing',
            },
            sla_events: [{ id: 1 }],
          },
        ],
      },
      { ListTable: true }
    );
    const table = wrapper.findComponent(ListTable);
    expect(table.props('serverSide')).toBe(true);
    expect(table.props('total')).toBe(60);
    expect(table.props('rows')[0]).toMatchObject({
      conversationId: 44,
      policy: 'Priority',
      labels: ['urgent', 'billing'],
    });
    expect(table.props('state').page).toBe(2);
    await table.vm.$emit('update:state', { ...table.props('state'), page: 3 });
    expect(wrapper.emitted('pageChange')[0]).toEqual([3]);
  });

  it('renders saved report metadata and keeps favorite, edit, and open actions', async () => {
    reportState.panelGet.mockResolvedValue({
      data: [
        {
          id: 9,
          name: 'Operación',
          description: 'Canal de soporte',
          date_preset: 'last_7_days',
          widgets: [{}, {}],
          filters: [{}],
          updated_at: 1792886400,
          favorite: true,
        },
      ],
    });
    const wrapper = mountReport(
      PanelsIndex,
      {},
      {
        Button: {
          props: ['label'],
          template: '<button>{{ label }}<slot /></button>',
        },
      }
    );
    await flushPromises();
    const table = wrapper.getComponent(CompactTable);
    expect(table.text(), table.get('tbody td').html()).toContain('Operación');
    expect(table.text()).toContain('Canal de soporte');
    expect(table.text()).toContain('2');
    expect(table.text()).toContain('1');
    expect(table.find('[aria-pressed="true"]').exists()).toBe(true);
    table.vm.$emit('action', { row: { id: 9 }, action: 'edit' });
    expect(reportState.push).toHaveBeenCalledWith({
      name: 'report_panels_edit',
      params: { id: 9 },
    });
    table.vm.$emit('action', { row: { id: 9 }, action: 'open' });
    expect(reportState.push).toHaveBeenCalledWith({
      name: 'report_panels_show',
      params: { id: 9 },
    });
  });
});
