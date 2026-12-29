import { vi } from 'vitest';
vi.mock('dashboard/composables/useCalendarTime', () => ({
  useCalendarTime: () => ({
    formatEventWhen: (value, locale) =>
      new Intl.DateTimeFormat(locale, {
        timeZone: 'America/Guayaquil',
        dateStyle: 'medium',
        timeStyle: 'short',
      }).format(new Date(value)),
  }),
}));
vi.mock('dashboard/components-next/UnsavedChangesGuard.vue', () => ({
  default: {
    template: '<div />',
    methods: { requestLeave: () => Promise.resolve(true) },
  },
}));
import { beforeEach, describe, expect, it } from 'vitest';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import { defineComponent, h, reactive, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import SalesPipeline from './SalesPipeline.vue';
import PipelineBoard from 'dashboard/components-next/SalesPipeline/PipelineBoard.vue';
import { OPPORTUNITY_SORT_ORDERS } from 'dashboard/helper/opportunityOrder';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import salesMessages from 'dashboard/i18n/locale/en/en.json';
import opportunityModule from 'dashboard/store/modules/opportunities';
import ContactAPI from 'dashboard/api/contacts';
import SalesPipelineAPI from 'dashboard/api/salesPipeline';
import StagesAPI from 'dashboard/api/pipelineStages';
import LostReasonsAPI from 'dashboard/api/opportunityLostReasons';
import OpportunitiesAPI from 'dashboard/api/opportunities';

const drag = vi.hoisted(() => ({ options: null }));
vi.mock('dashboard/composables/useDragDrop', () => ({
  useDragDrop: options => {
    drag.options = options;
  },
}));

const routerState = vi.hoisted(() => ({
  route: {
    name: 'sales_dashboard_index',
    params: { accountId: '8' },
    query: {},
  },
  push: vi.fn(),
  replace: vi.fn(),
  openDetail: vi.fn(),
  requestPendingAction: vi.fn(),
}));
const viewport = vi.hoisted(() => ({ isMobile: false }));
vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useBreakpoints: () => ({ smaller: () => ref(viewport.isMobile) }),
  useElementSize: () => ({ width: ref(viewport.isMobile ? 390 : 1000) }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => routerState.route,
  useRouter: () => ({ push: routerState.push, replace: routerState.replace }),
}));
vi.mock('dashboard/api/contacts', () => ({
  default: { get: vi.fn(), search: vi.fn() },
}));
vi.mock('dashboard/api/salesPipeline', () => ({
  default: { get: vi.fn(), activate: vi.fn(), update: vi.fn() },
}));
vi.mock('dashboard/api/pipelineStages', () => ({ default: { list: vi.fn() } }));
vi.mock('dashboard/api/opportunityLostReasons', () => ({
  default: { list: vi.fn() },
}));
vi.mock('dashboard/api/opportunities', () => ({
  default: {
    getTasks: vi.fn(),
    board: vi.fn(),
    show: vi.fn(),
    create: vi.fn(),
    move: vi.fn(),
    delete: vi.fn(),
    win: vi.fn(),
    lose: vi.fn(),
    reopen: vi.fn(),
  },
}));
vi.mock('dashboard/api/ApiClient', () => ({
  default: class {
    constructor() {
      this.url = '';
    }
  },
}));

const DialogStub = defineComponent({
  name: 'SalesDialogStub',
  props: {
    title: { type: String, default: '' },
    isLoading: { type: Boolean, default: false },
    disableConfirmButton: { type: Boolean, default: false },
    confirmButtonLabel: { type: String, default: '' },
    showConfirmButton: { type: Boolean, default: true },
    cancelButtonLabel: { type: String, default: '' },
  },
  emits: ['confirm'],
  setup(props, { expose, emit, slots }) {
    expose({ open: routerState.openDetail, close: vi.fn() });
    return () =>
      h('section', [
        h('h2', props.title),
        ...(slots.default?.() || []),
        props.cancelButtonLabel ? h('button', props.cancelButtonLabel) : null,
        props.showConfirmButton && props.confirmButtonLabel
          ? h(
              'button',
              {
                disabled: props.isLoading || props.disableConfirmButton,
                onClick: () => emit('confirm'),
              },
              props.confirmButtonLabel
            )
          : null,
      ]);
  },
});
const passthrough = defineComponent({
  props: {
    label: { type: String, default: '' },
    options: { type: Array, default: () => [] },
    modelValue: { type: [String, Number, Array], default: '' },
    type: { type: String, default: 'text' },
    disabled: { type: Boolean, default: false },
    isLoading: { type: Boolean, default: false },
  },
  emits: ['click', 'update:modelValue'],
  setup(props, { emit, slots }) {
    return () =>
      h('div', [
        props.label
          ? h('input', {
              'aria-label': props.label,
              value: props.modelValue,
              type: props.type,
              onInput: event => {
                const { value } = event.target;
                emit(
                  'update:modelValue',
                  props.type === 'number' && value !== ''
                    ? Number(value)
                    : value
                );
              },
            })
          : null,
        h(
          'button',
          {
            disabled: props.disabled,
            'aria-busy': props.isLoading,
            'data-option-count': props.options.length,
            onClick: () => emit('click'),
          },
          props.label
        ),
        ...props.options.map(option =>
          h(
            'button',
            { onClick: () => emit('update:modelValue', option.value) },
            option.label
          )
        ),
        ...(slots.default?.() || []),
        ...(slots.footer?.() || []),
      ]);
  },
});
const OpportunityDetailsStub = defineComponent({
  props: { opportunityId: { type: Number, default: null } },
  emits: ['deleteStarted', 'deleteFinished'],
  setup(props, { expose, emit }) {
    expose({
      requestPendingAction: routerState.requestPendingAction,
      requestLeave: () => Promise.resolve(true),
    });
    return () =>
      h('div', [
        h('span', 'Opportunity details'),
        h(
          'button',
          {
            'data-test': 'delete-start',
            onClick: () => emit('deleteStarted', props.opportunityId),
          },
          'Start delete'
        ),
        h(
          'button',
          {
            'data-test': 'delete-finish',
            onClick: () => emit('deleteFinished', props.opportunityId),
          },
          'Finish delete'
        ),
      ]);
  },
});
const render = ({
  role = 'administrator',
  settings = {},
  previouslyLoaded = false,
  stubs = {},
} = {}) => {
  const opportunities = {
    ...opportunityModule,
    state: JSON.parse(JSON.stringify(opportunityModule.state)),
  };
  if (previouslyLoaded) {
    opportunities.state.accountId = 8;
    opportunities.state.activated = true;
  }
  const store = createStore({
    state: { route: { name: routerState.route.name }, uiSettings: settings },
    actions: {
      updateUISettings({ state }, { uiSettings }) {
        state.uiSettings = { ...state.uiSettings, ...uiSettings };
      },
    },
    modules: {
      opportunities,
      accounts: {
        namespaced: true,
        actions: { get: () => Promise.resolve({ id: 8 }) },
      },
      agents: {
        namespaced: true,
        state: { records: [] },
        getters: { getAgents: state => state.records },
        actions: { get: () => Promise.resolve() },
      },
      inboxes: {
        namespaced: true,
        state: { records: [] },
        getters: { getInboxes: state => state.records },
        actions: { get: () => Promise.resolve() },
      },
    },
    getters: {
      getCurrentUser: () => ({ accounts: [{ id: 8, role }] }),
      getUISettings: state => state.uiSettings,
    },
  });
  const i18n = createI18n({
    legacy: false,
    locale: 'en',
    messages: {
      en: {
        ...salesMessages,
        GENERAL: { CLOSE: 'Close', TABLE: { NO_DATA: 'No data' } },
      },
    },
  });
  const wrapper = mount(SalesPipeline, {
    global: {
      plugins: [store, i18n],
      stubs: {
        Button: passthrough,
        Input: passthrough,
        ComboBox: passthrough,
        OutlinedSelectField: passthrough,
        EmptyStateLayout: {
          props: ['title', 'subtitle'],
          template:
            '<section><h2>{{ title }}</h2><p>{{ subtitle }}</p><slot name="actions" /></section>',
        },
        Dialog: DialogStub,
        SidePanel: DialogStub,
        TabBar: passthrough,
        Avatar: true,
        StageBadge: true,
        OpportunityDetails: OpportunityDetailsStub,
        ...stubs,
      },
    },
  });
  return { store, wrapper };
};
const contactPage = page => ({
  data: {
    payload: Array.from({ length: page === 1 ? 25 : 1 }, (_, index) => ({
      id: (page - 1) * 25 + index + 1,
      name: `Contact ${(page - 1) * 25 + index + 1}`,
    })),
    meta: { count: 26, current_page: page },
  },
});
const boardResponse = (sourceKind = 'open', targetKind = 'open') => ({
  data: {
    stages: [
      {
        id: 11,
        name: 'Source',
        kind: sourceKind,
        count: 1,
        amount_total: '10.00',
        opportunities: [
          {
            id: 51,
            status: sourceKind === 'open' ? 'open' : sourceKind,
            contact: { id: 31, name: 'Ana Example' },
            movement_at: 1796734800,
            stage_entered_at: 1796734800,
            stage: { id: 11, name: 'Source', kind: sourceKind },
            amount: '10.00',
            assignee: null,
          },
        ],
      },
      {
        id: 12,
        name: 'Target',
        kind: targetKind,
        count: 0,
        amount_total: '0.00',
        opportunities: [],
      },
    ],
  },
});
const simulateBoardDrop = async (wrapper, targetStageId = 12) => {
  const columns = wrapper.findComponent(PipelineBoard).props('columns');
  const opportunity = columns[0].opportunities[0];
  drag.options.onDragStart({ opportunity });
  drag.options.onDrop({
    id: opportunity.id,
    data: { opportunity },
    fromGroup: columns[0].id,
    toGroup: targetStageId,
  });
  drag.options.onDragEnd({ canceled: false });
  await flushPromises();
};

describe('SalesPipeline real entry and contact pagination', () => {
  it.each([
    ['inbox', 1, 'Inbox'],
    ['status', 'open', 'Status'],
  ])(
    'keeps the %s order available after clearing filters',
    async (key, value) => {
      OpportunitiesAPI.getTasks.mockResolvedValue({
        data: {
          payload: [
            {
              id: 51,
              contact: { id: 31, name: 'Ana Example' },
              status: 'open',
              movement_at: Date.now() / 1000 - 86460,
              stage_entered_at: 1796734800,
              stage: { id: 11, name: 'Quote', kind: 'open' },
              amount: '10.00',
              source: 'ad',
              days_in_stage: 1,
              stale: true,
            },
          ],
          meta: { count: 1, current_page: 1 },
        },
      });
      OpportunitiesAPI.show.mockResolvedValue({
        data: {
          id: 51,
          contact: { id: 31, name: 'Ana Example' },
          movement_at: 1796734800,
          stage_entered_at: 1796734800,
          amount: '10.00',
        },
      });
      const { wrapper } = render({ stubs: { Input: false } });
      await vi.waitFor(() =>
        expect(wrapper.find('tbody tr').exists()).toBe(true)
      );
      const toolbar = wrapper.findComponent(ListToolbar);
      toolbar.vm.$emit('filterChange', key, [value]);
      await flushPromises();
      const table = wrapper.findComponent({ name: 'OpportunitiesTable' });
      table.vm.$emit('sort', { sort: key, order: '' });
      await flushPromises();
      toolbar.vm.$emit('clear');
      await flushPromises();
      const sort = toolbar
        .props('filters')
        .find(filter => filter.key === 'sort');
      expect(sort.value).toBe(`${key}_asc`);
      expect(sort.options.some(option => option.value === `${key}_asc`)).toBe(
        true
      );
      expect(OpportunitiesAPI.getTasks).toHaveBeenLastCalledWith(
        expect.objectContaining({
          sort: `${key}_asc`,
          [`${key === 'inbox' ? 'inbox_id' : 'status'}`]: undefined,
        }),
        expect.anything()
      );
      wrapper.unmount();
    }
  );
  it('shows the sorted source in mobile cards', async () => {
    viewport.isMobile = true;
    let wrapper;
    try {
      OpportunitiesAPI.getTasks.mockResolvedValue({
        data: {
          payload: [
            {
              id: 51,
              contact: { id: 31, name: 'Ana Example' },
              status: 'open',
              movement_at: Date.now() / 1000 - 86460,
              stage_entered_at: 1796734800,
              stage: { id: 11, name: 'Quote', kind: 'open' },
              amount: '10.00',
              source: 'ad',
              days_in_stage: 1,
              stale: true,
            },
          ],
          meta: { count: 1, current_page: 1 },
        },
      });
      OpportunitiesAPI.show.mockResolvedValue({
        data: {
          id: 51,
          contact: { id: 31, name: 'Ana Example' },
          movement_at: 1796734800,
          stage_entered_at: 1796734800,
          amount: '10.00',
        },
      });
      ({ wrapper } = render());
      await vi.waitFor(() =>
        expect(wrapper.find('[data-compact-card]').exists()).toBe(true)
      );
      wrapper
        .findComponent({ name: 'OpportunitiesTable' })
        .vm.$emit('sort', { sort: 'source', order: '' });
      await flushPromises();
      expect(
        wrapper
          .findComponent(ListToolbar)
          .props('filters')
          .find(filter => filter.key === 'sort').value
      ).toBe('source_asc');
      expect(wrapper.get('[data-compact-card]').text()).toContain('Ad');
    } finally {
      wrapper?.unmount();
      viewport.isMobile = false;
    }
  });
  beforeEach(() => {
    routerState.route = reactive({
      name: 'sales_dashboard_index',
      params: { accountId: '8' },
      query: {},
    });
    vi.clearAllMocks();
    SalesPipelineAPI.get.mockResolvedValue({
      data: { activated: true, stages: [], lost_reasons: [] },
    });
    StagesAPI.list.mockResolvedValue({ data: [] });
    LostReasonsAPI.list.mockResolvedValue({ data: [] });
    OpportunitiesAPI.getTasks.mockResolvedValue({
      data: { payload: [], meta: { count: 0, current_page: 1 } },
    });
    OpportunitiesAPI.board.mockResolvedValue({ data: { stages: [] } });
    routerState.openDetail.mockClear();
    routerState.requestPendingAction.mockClear();
  });

  it('removes the load notice when a later filter request succeeds', async () => {
    const { wrapper } = render();
    await flushPromises();
    OpportunitiesAPI.getTasks.mockRejectedValueOnce(new Error('local failure'));
    const searchInput = wrapper.getComponent({ name: 'SearchInput' });
    searchInput.vm.$emit('update:modelValue', 'fails');
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain(salesMessages.SALES_PIPELINE.LOAD_ERROR)
    );
    OpportunitiesAPI.getTasks.mockResolvedValueOnce({
      data: { payload: [], meta: { count: 0, current_page: 1 } },
    });
    searchInput.vm.$emit('update:modelValue', 'recovers');
    await vi.waitFor(() =>
      expect(wrapper.text()).not.toContain(
        salesMessages.SALES_PIPELINE.LOAD_ERROR
      )
    );
    wrapper.unmount();
  });

  it('locks the create dialog during submission and retains the draft on failure', async () => {
    ContactAPI.get.mockResolvedValue({
      data: {
        payload: [{ id: 31, name: 'Real contact' }],
        meta: { count: 1, current_page: 1 },
      },
    });
    let reject;
    OpportunitiesAPI.create.mockReturnValue(
      new Promise((_, fail) => {
        reject = fail;
      })
    );
    const { wrapper } = render();
    await flushPromises();
    await wrapper
      .findAll('header button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Real contact')
      .trigger('click');
    await wrapper
      .get(`input[aria-label="${salesMessages.SALES_PIPELINE.AMOUNT}"]`)
      .setValue('123');
    const dialog = wrapper
      .findAllComponents({ name: 'SalesDialogStub' })
      .find(
        item =>
          item.props('confirmButtonLabel') ===
          salesMessages.SALES_PIPELINE.CREATE
      );
    dialog.vm.$emit('confirm');
    await flushPromises();
    expect(dialog.props('isLoading')).toBe(true);
    expect(
      wrapper.get('[data-create-fields]').attributes('disabled')
    ).toBeDefined();
    dialog.vm.$emit('confirm');
    expect(OpportunitiesAPI.create).toHaveBeenCalledTimes(1);
    reject(new Error('local failure'));
    await flushPromises();
    expect(dialog.props('isLoading')).toBe(false);
    expect(
      wrapper.get(`input[aria-label="${salesMessages.SALES_PIPELINE.AMOUNT}"]`)
        .element.value
    ).toBe('123');
    expect(wrapper.findComponent(ComboBox).props('modelValue')).toBe(31);
    wrapper.unmount();
  });

  it('creates globally with contact, amount, and owner only', async () => {
    ContactAPI.get.mockResolvedValue({
      data: {
        payload: [{ id: 31, name: 'Real contact' }],
        meta: { count: 1, current_page: 1 },
      },
    });
    OpportunitiesAPI.create.mockResolvedValue({
      data: {
        id: 41,
        status: 'open',
        contact: { id: 31, name: 'Real contact' },
      },
    });
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 41,
        status: 'open',
        contact: { id: 31, name: 'Real contact' },
      },
    });
    const { wrapper } = render();
    await vi.waitFor(() =>
      expect(
        wrapper
          .findAll('header button')
          .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
          .exists()
      ).toBe(true)
    );
    await wrapper
      .findAll('header button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await vi.waitFor(() => expect(ContactAPI.get).toHaveBeenCalled());
    await wrapper
      .findAll('button')
      .find(button => button.text() === 'Real contact')
      .trigger('click');
    const createDialog = wrapper
      .findAll('section')
      .find(section =>
        section.text().includes(salesMessages.SALES_PIPELINE.NEW)
      );
    expect(
      createDialog.findAll('input').map(input => input.attributes('aria-label'))
    ).toEqual([
      salesMessages.SALES_PIPELINE.CONTACT,
      salesMessages.SALES_PIPELINE.AMOUNT,
      salesMessages.SALES_PIPELINE.OWNER,
    ]);
    await wrapper
      .findAll('button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.CREATE)
      .trigger('click');
    await vi.waitFor(() => expect(OpportunitiesAPI.create).toHaveBeenCalled());
    const payload = OpportunitiesAPI.create.mock.calls[0][0];
    expect(payload).toMatchObject({
      contact_id: 31,
      assignee_id: null,
      amount: null,
    });
    expect(payload).not.toHaveProperty('conversation_id');
  });

  it('lists sales in the compact table and as a card per sale on phones', async () => {
    OpportunitiesAPI.getTasks.mockResolvedValue({
      data: {
        payload: [
          {
            id: 51,
            contact: { id: 31, name: 'Ana Example' },
            status: 'open',
            movement_at: Date.now() / 1000 - 86460,
            stage_entered_at: 1796734800,
            stage: { id: 11, name: 'Quote', kind: 'open' },
            amount: '10.00',
            source: 'ad',
            days_in_stage: 1,
            stale: true,
          },
        ],
        meta: { count: 1, current_page: 1 },
      },
    });
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 51,
        contact: { id: 31, name: 'Ana Example' },
        movement_at: 1796734800,
        stage_entered_at: 1796734800,
        stage: { id: 11, name: 'Quote', kind: 'open' },
        status: 'open',
        source: 'ad',
        amount: '10.00',
      },
    });
    const { wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.find('[data-sales-table]').exists()).toBe(true)
    );
    const table = wrapper.get('[data-sales-table]');
    expect(table.findAll('th')).toHaveLength(7);
    expect(table.text()).not.toContain(
      salesMessages.SALES_PIPELINE.PANEL.IN_STAGE
    );
    const row = table.get('tbody tr');
    ['Ana Example', '10.00', '1 day', 'No data', 'Ad'].forEach(text =>
      expect(row.text()).toContain(text)
    );
    expect(row.text()).not.toContain('1 days');
    expect(row.findAll('time')).toHaveLength(1);
    expect(row.get('time').attributes('data-tip')).toBeTruthy();
    // The primary button opens the sale; administrators also have the shared actions menu.
    expect(row.findAll('button')).toHaveLength(5);
    await row.get('button').trigger('click');
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.show).toHaveBeenCalledWith(51, expect.anything())
    );
    // The selected sale stays visible while the shared table budgets its space.
    await vi.waitFor(() =>
      expect(
        wrapper
          .findComponent({ name: 'OpportunitiesTable' })
          .props('selectedId')
      ).toBe(51)
    );
    expect(table.get('tbody tr').text()).toContain('10.00');
    expect(table.get('tbody tr').text()).not.toContain('Unassigned');
    wrapper.unmount();

    viewport.isMobile = true;
    try {
      const { wrapper: phone } = render();
      await vi.waitFor(() =>
        expect(phone.findAll('[data-compact-card]')).toHaveLength(1)
      );
      const card = phone.get('[data-compact-card]');
      ['Ana Example', '10.00'].forEach(text =>
        expect(card.text()).toContain(text)
      );
      expect(card.find('[data-opportunity-cell="51-stage"]').exists()).toBe(
        true
      );
      expect(phone.find('table').exists()).toBe(false);
      phone.unmount();
    } finally {
      viewport.isMobile = false;
    }
  });

  it('keeps a refused creation inside its window, without a load error behind', async () => {
    ContactAPI.get.mockResolvedValue({
      data: {
        payload: [{ id: 31, name: 'Real contact' }],
        meta: { count: 1, current_page: 1 },
      },
    });
    OpportunitiesAPI.create.mockRejectedValue({
      message: 'Request failed with status code 422',
      response: { data: { error: 'open_opportunity_restricted' } },
    });
    const { wrapper, store } = render();
    await vi.waitFor(() =>
      expect(
        wrapper
          .findAll('header button')
          .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
          .exists()
      ).toBe(true)
    );
    const press = label =>
      wrapper
        .findAll('button')
        .find(button => button.text() === label)
        .trigger('click');
    await wrapper
      .findAll('header button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await flushPromises();
    await press('Real contact');
    await press(salesMessages.SALES_PIPELINE.CREATE);
    await flushPromises();
    expect(wrapper.text()).toContain(
      salesMessages.SALES_PIPELINE.OPEN_RESTRICTED
    );
    expect(wrapper.text()).not.toContain('status code');
    expect(wrapper.text()).not.toContain(
      salesMessages.SALES_PIPELINE.LOAD_ERROR
    );
    expect(store.state.opportunities.uiFlags.error).toBeNull();
  });

  it('requires a contact before sending the global create request', async () => {
    ContactAPI.get.mockResolvedValue({
      data: {
        payload: [{ id: 31, name: 'Real contact' }],
        meta: { count: 1, current_page: 1 },
      },
    });
    const { wrapper } = render();
    await vi.waitFor(() =>
      expect(
        wrapper
          .findAll('header button')
          .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
          .exists()
      ).toBe(true)
    );
    await wrapper
      .findAll('header button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await wrapper
      .findAll('button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.CREATE)
      .trigger('click');
    await flushPromises();
    expect(OpportunitiesAPI.create).not.toHaveBeenCalled();
    expect(wrapper.text()).toContain(
      salesMessages.SALES_PIPELINE.CONTACT_REQUIRED
    );
  });

  it('moves an open opportunity by dragging between open board stages', async () => {
    routerState.route.name = 'sales_dashboard_board';
    OpportunitiesAPI.board.mockResolvedValue(boardResponse());
    OpportunitiesAPI.move.mockResolvedValue({
      data: {
        id: 51,
        status: 'open',
        contact: { id: 31, name: 'Ana Example' },
        movement_at: 1796734800,
        stage_entered_at: 1796734800,
        stage: { id: 12, name: 'Target', kind: 'open' },
      },
    });
    const { wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.find('ul[data-stage-id="11"]').exists()).toBe(true)
    );

    await simulateBoardDrop(wrapper);

    await vi.waitFor(() => expect(OpportunitiesAPI.move).toHaveBeenCalled());
    expect(OpportunitiesAPI.move).toHaveBeenCalledTimes(1);
    expect(OpportunitiesAPI.move).toHaveBeenCalledWith(51, {
      pipeline_stage_id: 12,
      reason: 'drag',
    });
  });

  it('keeps the server card in place and reports a failed drag transition', async () => {
    routerState.route.name = 'sales_dashboard_board';
    OpportunitiesAPI.board.mockResolvedValue(boardResponse());
    OpportunitiesAPI.move.mockRejectedValue(new Error('move unavailable'));
    const { store, wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.find('ul[data-stage-id="11"]').exists()).toBe(true)
    );

    await simulateBoardDrop(wrapper);

    await vi.waitFor(() =>
      expect(wrapper.text()).toContain(salesMessages.SALES_PIPELINE.MOVE_ERROR)
    );
    expect(store.getters['opportunities/getById'](51).stage.id).toBe(11);
    expect(wrapper.find('ul[data-stage-id="11"]').text()).toContain(
      'Ana Example'
    );
    expect(wrapper.find('ul[data-stage-id="12"]').text()).not.toContain(
      'Ana Example'
    );
  });

  it('does not reopen a closed opportunity by dragging', async () => {
    routerState.route.name = 'sales_dashboard_board';
    OpportunitiesAPI.board.mockResolvedValue(boardResponse('lost', 'open'));
    const { wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.find('ul[data-stage-id="11"]').exists()).toBe(true)
    );
    await simulateBoardDrop(wrapper);
    expect(OpportunitiesAPI.reopen).not.toHaveBeenCalled();
  });

  it('opens explicit reopening from the card menu without changing the sale before confirmation', async () => {
    routerState.route.name = 'sales_dashboard_board';
    OpportunitiesAPI.board.mockResolvedValue(boardResponse('lost', 'open'));
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 51,
        status: 'lost',
        contact: { id: 31, name: 'Ana Example' },
        movement_at: 1796734800,
        stage_entered_at: 1796734800,
        stage: { id: 11, kind: 'lost' },
      },
    });
    const { wrapper, store } = render();
    await vi.waitFor(() =>
      expect(store.state.opportunities.board.length).toBe(2)
    );
    await wrapper.findComponent(PipelineBoard).vm.$emit('action', {
      opportunity: store.state.opportunities.board[0].opportunities[0],
      action: 'reopen',
    });
    await vi.waitFor(() =>
      expect(routerState.requestPendingAction).toHaveBeenCalledWith(
        'reopen',
        undefined
      )
    );
    expect(OpportunitiesAPI.reopen).not.toHaveBeenCalled();
  });

  it.each([
    ['won', 'win'],
    ['lost', 'lose'],
  ])(
    'uses the existing %s confirmation flow when dropped there',
    async (kind, action) => {
      routerState.route.name = 'sales_dashboard_board';
      OpportunitiesAPI.board.mockResolvedValue(boardResponse('open', kind));
      OpportunitiesAPI.show.mockResolvedValue({
        data: {
          id: 51,
          status: 'open',
          contact: { id: 31, name: 'Ana Example' },
          movement_at: 1796734800,
          stage_entered_at: 1796734800,
          stage: { id: 11, name: 'Source', kind: 'open' },
          stage_changes: [],
        },
      });
      const { wrapper } = render();
      await vi.waitFor(() =>
        expect(wrapper.find('ul[data-stage-id="11"]').exists()).toBe(true)
      );

      await simulateBoardDrop(wrapper);

      await vi.waitFor(() =>
        expect(routerState.requestPendingAction).toHaveBeenCalledWith(action)
      );
      expect(OpportunitiesAPI.win).not.toHaveBeenCalled();
      expect(OpportunitiesAPI.lose).not.toHaveBeenCalled();
    }
  );

  it('does not request a transition between closed stages', async () => {
    routerState.route.name = 'sales_dashboard_board';
    OpportunitiesAPI.board.mockResolvedValue(boardResponse('lost', 'won'));
    const { wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.find('ul[data-stage-id="11"]').exists()).toBe(true)
    );

    await simulateBoardDrop(wrapper);

    expect(OpportunitiesAPI.move).not.toHaveBeenCalled();
    expect(OpportunitiesAPI.reopen).not.toHaveBeenCalled();
    expect(OpportunitiesAPI.win).not.toHaveBeenCalled();
    expect(OpportunitiesAPI.lose).not.toHaveBeenCalled();
  });

  it('opens a deep-linked record only after cold account/pipeline initialization', async () => {
    routerState.route.query = { opportunity: '42' };
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 42,
        status: 'open',
        contact: { id: 7, name: 'Real contact' },
        stage: { id: 10, name: 'Real stage' },
        stage_changes: [],
      },
    });
    const { store, wrapper } = render();
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.show).toHaveBeenCalledWith(42, expect.anything())
    );
    expect(store.state.opportunities.accountId).toBe(8);
    expect(store.state.opportunities.byId[42].contact.name).toBe(
      'Real contact'
    );
    expect(routerState.openDetail).toHaveBeenCalledTimes(1);
    const detailDialog = wrapper
      .findAllComponents(DialogStub)
      .find(dialog => dialog.props('title') === 'Real contact');
    expect(detailDialog.attributes('modal')).toBe('false');
    expect(detailDialog.attributes('full-screen-on-mobile')).toBeDefined();
  });

  it('closes the panel with a neutral notice when access to the sale is lost', async () => {
    routerState.route.query = { opportunity: '42' };
    OpportunitiesAPI.show.mockResolvedValue({
      data: { id: 42, contact: { id: 7, name: 'Real contact' } },
    });
    const { store, wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('Opportunity details')
    );
    OpportunitiesAPI.show.mockRejectedValue({ response: { status: 404 } });
    await store.dispatch('opportunities/handleInvalidated', {
      account_id: 8,
      access_changed: true,
    });
    await flushPromises();
    expect(wrapper.text()).not.toContain('Opportunity details');
    expect(wrapper.text()).not.toContain('Real contact');
    expect(wrapper.text()).toContain(salesMessages.SALES_PIPELINE.NOT_FOUND);
  });

  it('closes a record deleted here without showing the not-found notice', async () => {
    routerState.route.query = { opportunity: '42' };
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 42,
        status: 'open',
        contact: { id: 7, name: 'Real contact' },
      },
    });
    OpportunitiesAPI.delete.mockResolvedValue({});
    const { store, wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('Opportunity details')
    );

    await wrapper.find('[data-test="delete-start"]').trigger('click');
    await store.dispatch('opportunities/remove', { accountId: 8, id: 42 });
    await flushPromises();

    expect(wrapper.text()).not.toContain('Opportunity details');
    expect(wrapper.text()).not.toContain(
      salesMessages.SALES_PIPELINE.NOT_FOUND
    );
    expect(routerState.replace).toHaveBeenCalledWith({
      query: { opportunity: undefined },
    });
  });

  it('keeps a record selected when its requested deletion fails', async () => {
    routerState.route.query = { opportunity: '42' };
    OpportunitiesAPI.show.mockResolvedValue({
      data: {
        id: 42,
        status: 'open',
        contact: { id: 7, name: 'Real contact' },
      },
    });
    OpportunitiesAPI.delete.mockRejectedValue({ response: { status: 500 } });
    const { store, wrapper } = render();
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('Opportunity details')
    );

    await wrapper.find('[data-test="delete-start"]').trigger('click');
    await expect(
      store.dispatch('opportunities/remove', { accountId: 8, id: 42 })
    ).rejects.toEqual({ response: { status: 500 } });
    await wrapper.find('[data-test="delete-finish"]').trigger('click');
    await flushPromises();

    expect(wrapper.text()).toContain('Opportunity details');
    expect(wrapper.text()).not.toContain(
      salesMessages.SALES_PIPELINE.NOT_FOUND
    );
  });

  it('clears a deep link and reports an actual 404 without keeping stale detail', async () => {
    routerState.route.query = { opportunity: '42' };
    OpportunitiesAPI.show.mockRejectedValue({
      response: { status: 404, data: {} },
    });
    const { store, wrapper } = render();
    await vi.waitFor(() => expect(routerState.replace).toHaveBeenCalled());
    expect(store.state.opportunities.selected).toBeNull();
    expect(wrapper.text()).toContain(salesMessages.SALES_PIPELINE.NOT_FOUND);
  });

  it('keeps only the newest deep-link request when query changes mid-flight', async () => {
    routerState.route.query = { opportunity: '42' };
    let resolveOld;
    let resolveNew;
    OpportunitiesAPI.show
      .mockReturnValueOnce(
        new Promise(resolve => {
          resolveOld = resolve;
        })
      )
      .mockReturnValueOnce(
        new Promise(resolve => {
          resolveNew = resolve;
        })
      );
    const { store } = render();
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.show).toHaveBeenCalledTimes(1)
    );
    routerState.route.query.opportunity = '43';
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.show).toHaveBeenCalledTimes(2)
    );
    resolveNew({
      data: {
        id: 43,
        status: 'open',
        contact: { id: 8, name: 'Latest' },
        stage_changes: [],
      },
    });
    await vi.waitFor(() =>
      expect(routerState.openDetail).toHaveBeenCalledTimes(1)
    );
    resolveOld({
      data: {
        id: 42,
        status: 'open',
        contact: { id: 7, name: 'Stale' },
        stage_changes: [],
      },
    });
    await flushPromises();
    expect(store.state.opportunities.selected.id).toBe(43);
    expect(store.state.opportunities.byId[42]).toBeUndefined();
  });

  it('uses index count and current_page to expose and load page two', async () => {
    ContactAPI.get.mockImplementation(page =>
      Promise.resolve(contactPage(page))
    );
    const { wrapper } = render();
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await vi.waitFor(() =>
      expect(ContactAPI.get).toHaveBeenCalledWith(
        1,
        'name',
        '',
        25,
        expect.anything()
      )
    );
    const loadMore = wrapper
      .findAll('button')
      .find(
        button =>
          button.text() === salesMessages.SALES_PIPELINE.LOAD_MORE_CONTACTS
      );
    expect(loadMore).toBeTruthy();
    await loadMore.trigger('click');
    await vi.waitFor(() =>
      expect(ContactAPI.get).toHaveBeenCalledWith(
        2,
        'name',
        '',
        25,
        expect.anything()
      )
    );
    expect(wrapper.findComponent(passthrough).exists()).toBe(true);
  });

  it('uses server has_more for paged contact search results', async () => {
    ContactAPI.search.mockResolvedValue({
      data: {
        payload: [{ id: 91, name: 'Matched' }],
        meta: { has_more: true },
      },
    });
    const { wrapper } = render();
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await wrapper
      .findAllComponents(ComboBox)
      .find(
        field => field.props('label') === salesMessages.SALES_PIPELINE.CONTACT
      )
      .vm.$emit('search', 'needle');
    await vi.waitFor(() =>
      expect(ContactAPI.search).toHaveBeenCalledWith(
        'needle',
        1,
        'name',
        '',
        expect.objectContaining({ perPage: 25 })
      )
    );
    await flushPromises();
    const loadMore = wrapper
      .findAll('button')
      .find(
        button =>
          button.text() === salesMessages.SALES_PIPELINE.LOAD_MORE_CONTACTS
      );
    await loadMore.trigger('click');
    await vi.waitFor(() =>
      expect(ContactAPI.search).toHaveBeenCalledWith(
        'needle',
        2,
        'name',
        '',
        expect.objectContaining({ perPage: 25 })
      )
    );
  });

  it('keeps page one contacts visible and reports a failed page two request', async () => {
    ContactAPI.get.mockResolvedValueOnce(contactPage(1)).mockRejectedValueOnce({
      response: { data: { message: 'Page two unavailable' } },
    });
    const { wrapper } = render();
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === salesMessages.SALES_PIPELINE.NEW)
      .trigger('click');
    await vi.waitFor(() => expect(ContactAPI.get).toHaveBeenCalledTimes(1));
    await wrapper
      .findAll('button')
      .find(
        button =>
          button.text() === salesMessages.SALES_PIPELINE.LOAD_MORE_CONTACTS
      )
      .trigger('click');
    await vi.waitFor(() =>
      expect(wrapper.text()).toContain('Page two unavailable')
    );
    expect(
      wrapper
        .findAll('button')
        .find(button => button.text() === salesMessages.SALES_PIPELINE.CONTACT)
        .attributes('data-option-count')
    ).toBe('25');
  });
  it('offers the same sort menu when the list needs cards inside a narrow container', async () => {
    OpportunitiesAPI.getTasks.mockResolvedValue({
      data: {
        payload: [boardResponse().data.stages[0].opportunities[0]],
        meta: { count: 1, current_page: 1 },
      },
    });
    const { wrapper } = render();
    await flushPromises();
    const table = wrapper.findComponent({ name: 'OpportunitiesTable' });
    table.vm.$emit('sortVisibilityChange', false);
    await flushPromises();
    const toolbar = wrapper.findComponent(ListToolbar);
    expect(toolbar.props('responsiveFilters')).toBe(true);
    expect(
      toolbar.props('filters').find(filter => filter.key === 'sort').options
    ).toHaveLength(OPPORTUNITY_SORT_ORDERS.length);
  });

  it('shares search and common filters across list and board', async () => {
    const { wrapper } = render({ stubs: { Input: false } });
    await flushPromises();
    const toolbar = wrapper.findComponent(ListToolbar);
    toolbar.vm.$emit('update:searchQuery', 'Alex');
    toolbar.vm.$emit('filterChange', 'owner', ['0']);
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.getTasks).toHaveBeenLastCalledWith(
        expect.objectContaining({ q: 'Alex', assignee_id: ['0'] }),
        expect.anything()
      )
    );
    routerState.route.name = 'sales_dashboard_board';
    await flushPromises();
    expect(toolbar.props('searchPlaceholder')).toBe(
      salesMessages.SALES_PIPELINE.SEARCH_PLACEHOLDER
    );
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.board).toHaveBeenLastCalledWith(
        expect.objectContaining({ q: 'Alex', assignee_id: ['0'] }),
        expect.anything()
      )
    );
    routerState.route.name = 'sales_dashboard_index';
    await flushPromises();
    expect(toolbar.props('searchQuery')).toBe('Alex');
    toolbar.vm.$emit('clear');
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.getTasks).toHaveBeenLastCalledWith(
        expect.objectContaining({ q: undefined, assignee_id: undefined }),
        expect.anything()
      )
    );
  });

  it('restores the personal order, sends it to the server and saves a change', async () => {
    routerState.route.name = 'sales_dashboard_board';
    const { wrapper, store } = render({
      settings: { sales_pipeline_sort: 'amount_asc' },
      previouslyLoaded: true,
    });
    await vi.waitFor(() => expect(OpportunitiesAPI.board).toHaveBeenCalled());
    expect(OpportunitiesAPI.board).toHaveBeenLastCalledWith(
      expect.objectContaining({ sort: 'amount_asc' }),
      expect.anything()
    );
    expect(
      wrapper
        .findComponent(ListToolbar)
        .props('filters')
        .find(filter => filter.key === 'sort').showChip
    ).toBe(true);
    await new Promise(resolve => {
      setTimeout(resolve, 20);
    });
    expect(OpportunitiesAPI.board).toHaveBeenCalledTimes(1);
    wrapper
      .findComponent(ListToolbar)
      .vm.$emit('filterChange', 'sort', 'oldest_movement');
    await flushPromises();
    expect(store.state.uiSettings.sales_pipeline_sort).toBe('oldest_movement');
    await vi.waitFor(() =>
      expect(OpportunitiesAPI.board).toHaveBeenLastCalledWith(
        expect.objectContaining({ sort: 'oldest_movement' }),
        expect.anything()
      )
    );
  });

  it('restores and saves per-user, per-account filters including unassigned', async () => {
    routerState.route.name = 'sales_dashboard_board';
    const { wrapper, store } = render({
      settings: {
        sales_pipeline_filters: {
          8: { assigneeId: '0', inboxId: 'all', source: 'ad' },
        },
      },
    });
    await vi.waitFor(() => expect(OpportunitiesAPI.board).toHaveBeenCalled());
    expect(OpportunitiesAPI.board).toHaveBeenLastCalledWith(
      expect.objectContaining({ assignee_id: ['0'], source: ['ad'] }),
      expect.anything()
    );
    wrapper
      .findComponent(ListToolbar)
      .vm.$emit('filterChange', 'source', ['organic', 'ad']);
    await flushPromises();
    expect(store.state.uiSettings.sales_pipeline_filters[8].source).toEqual([
      'organic',
      'ad',
    ]);
  });

  it.each(['administrator', 'agent'])(
    'shows the inactive state for %s without offering agents setup',
    async role => {
      SalesPipelineAPI.get.mockResolvedValue({
        data: { activated: false, stages: [], lost_reasons: [] },
      });
      const { wrapper } = render({ role });
      await flushPromises();
      expect(wrapper.text()).toContain(
        salesMessages.SALES_PIPELINE[
          role === 'administrator' ? 'ACTIVATE_TITLE' : 'NOT_ACTIVE_TITLE'
        ]
      );
      expect(
        wrapper
          .findAll('button')
          .some(
            button =>
              button.text() === salesMessages.SALES_PIPELINE.CONFIGURE_PIPELINE
          )
      ).toBe(role === 'administrator');
    }
  );
});
