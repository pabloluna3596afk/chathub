import { createStore } from 'vuex';
import { mount, flushPromises } from '@vue/test-utils';
import { defineComponent, h } from 'vue';
import ConversationOpportunityPanel from '../ConversationOpportunityPanel.vue';
import opportunities from 'dashboard/store/modules/opportunities';
import SalesPipelineAPI from 'dashboard/api/salesPipeline';
import OpportunitiesAPI from 'dashboard/api/opportunities';

vi.mock('dashboard/api/salesPipeline', () => ({ default: { get: vi.fn() } }));
vi.mock('dashboard/api/opportunities', () => ({
  default: { getByContact: vi.fn(), show: vi.fn(), create: vi.fn() },
}));
vi.mock('../OpportunityDetails.vue', () => ({
  default: defineComponent({
    props: { opportunityId: { type: Number, required: true } },
    setup: props => () =>
      h('div', { 'data-testid': 'details' }, props.opportunityId),
  }),
}));

const render = (overrides = {}) => {
  const store = createStore({
    modules: {
      opportunities: {
        ...opportunities,
        state: {
          ...JSON.parse(JSON.stringify(opportunities.state)),
          accountId: 8,
          activated: true,
          pipelineLoaded: true,
          settings: { reentryDays: 7 },
          ...overrides,
        },
      },
      agents: { namespaced: true, actions: { get: vi.fn() } },
    },
  });
  const wrapper = mount(ConversationOpportunityPanel, {
    props: { accountId: 8, contactId: 31, conversationDisplayId: 7 },
    global: { plugins: [store], mocks: { $t: key => key } },
  });
  return { wrapper, store };
};

describe('ConversationOpportunityPanel', () => {
  beforeEach(() => {
    OpportunitiesAPI.getByContact.mockResolvedValue({
      data: { payload: [], meta: { count: 0 } },
    });
    SalesPipelineAPI.get.mockResolvedValue({
      data: {
        activated: true,
        stages: [],
        lost_reasons: [],
        settings: { reentry_days: 7 },
      },
    });
  });
  it('uses the parent catalog and shows skeleton then empty state', async () => {
    let resolveContact;
    OpportunitiesAPI.getByContact.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveContact = resolve;
        })
    );
    const { wrapper } = render();
    await wrapper.vm.$nextTick();
    expect(wrapper.findAll('.animate-pulse > div')).toHaveLength(3);
    resolveContact({ data: { payload: [], meta: { count: 0 } } });
    await flushPromises();
    expect(wrapper.text()).toContain('SALES_PIPELINE.PANEL.NONE');
    expect(wrapper.text()).toContain('SALES_PIPELINE.CREATE');
    expect(SalesPipelineAPI.get).not.toHaveBeenCalled();
  });
  it('shows an open opportunity and reloads the same contact for another conversation', async () => {
    const record = { id: 90, status: 'open', contact: { id: 31 } };
    OpportunitiesAPI.getByContact.mockResolvedValue({
      data: { payload: [record] },
    });
    OpportunitiesAPI.show.mockResolvedValue({ data: record });
    const { wrapper } = render();
    await flushPromises();
    expect(wrapper.get('[data-testid="details"]').text()).toBe('90');
    await wrapper.setProps({ conversationDisplayId: 8 });
    await flushPromises();
    expect(wrapper.get('[data-testid="details"]').text()).toBe('90');
    expect(OpportunitiesAPI.getByContact).toHaveBeenLastCalledWith(
      31,
      { status: 'open' },
      expect.anything()
    );
  });
  it.each(['won', 'lost'])(
    'shows a recent %s sale without creating a new one',
    async status => {
      const record = {
        id: 90,
        status,
        closed_at: Math.floor(Date.now() / 1000),
        contact: { id: 31 },
      };
      OpportunitiesAPI.getByContact.mockImplementation((_id, params) =>
        Promise.resolve({
          data: { payload: params.status ? [] : [record], meta: { count: 1 } },
        })
      );
      OpportunitiesAPI.show.mockResolvedValue({ data: record });
      const { wrapper } = render();
      await flushPromises();
      expect(wrapper.get('[data-testid="details"]').text()).toBe('90');
      expect(wrapper.text()).not.toContain('SALES_PIPELINE.CREATE');
    }
  );
  it('shows the last sale and create action after the configured reentry period', async () => {
    const record = {
      id: 90,
      status: 'won',
      closed_at: Math.floor(Date.now() / 1000) - 8 * 86400,
      contact: { id: 31 },
    };
    OpportunitiesAPI.getByContact.mockImplementation((_id, params) =>
      Promise.resolve({
        data: { payload: params.status ? [] : [record], meta: { count: 1 } },
      })
    );
    OpportunitiesAPI.show.mockResolvedValue({ data: record });
    const { wrapper } = render();
    await flushPromises();
    expect(wrapper.text()).toContain('SALES_PIPELINE.PANEL.NONE');
    expect(wrapper.text()).toContain('SALES_PIPELINE.PANEL.LAST_SALE');
    expect(wrapper.text()).toContain('SALES_PIPELINE.CREATE');
  });
  it('exposes contact errors and retries', async () => {
    OpportunitiesAPI.getByContact.mockRejectedValueOnce(
      new Error('unavailable')
    );
    const { wrapper } = render();
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'SALES_PIPELINE.PANEL.ERROR'
    );
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
  });
  it('retries catalog errors through the existing action', async () => {
    const { wrapper, store } = render({ activated: false });
    store.state.opportunities.uiFlags.error = new Error('catalog unavailable');
    await flushPromises();
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(SalesPipelineAPI.get).toHaveBeenCalledOnce();
    expect(wrapper.text()).toContain('SALES_PIPELINE.CREATE');
  });
  it('does not fetch contact records or show actions when inactive', async () => {
    const { wrapper } = render({ activated: false });
    await flushPromises();
    expect(OpportunitiesAPI.getByContact).not.toHaveBeenCalled();
    expect(wrapper.find('button').exists()).toBe(false);
  });
  it('keeps a loaded opportunity visible after a mutation error', async () => {
    const record = { id: 90, status: 'open', contact: { id: 31 } };
    OpportunitiesAPI.getByContact.mockResolvedValue({
      data: { payload: [record] },
    });
    OpportunitiesAPI.show.mockResolvedValue({ data: record });
    const { wrapper, store } = render();
    await flushPromises();
    store.state.opportunities.uiFlags.error = new Error('invalid_amount');
    await wrapper.vm.$nextTick();
    expect(wrapper.get('[data-testid="details"]').text()).toBe('90');
    expect(wrapper.text()).not.toContain('SALES_PIPELINE.PANEL.ERROR');
  });
  it('creates an opportunity with the current contact and public conversation ID', async () => {
    const record = { id: 91, status: 'open', contact: { id: 31 } };
    const { wrapper } = render();
    await flushPromises();
    OpportunitiesAPI.create.mockResolvedValue({ data: record });
    OpportunitiesAPI.getByContact.mockResolvedValue({
      data: { payload: [record] },
    });
    OpportunitiesAPI.show.mockResolvedValue({ data: record });
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(OpportunitiesAPI.create).toHaveBeenCalledWith({
      contact_id: 31,
      conversation_display_id: 7,
      assignee_id: null,
      amount: null,
    });
    expect(wrapper.get('[data-testid="details"]').text()).toBe('91');
  });
  it('shows nothing of a sale in an inbox without access and explains the refusal', async () => {
    // The API leaves the sale out of the answer and refuses a second one.
    OpportunitiesAPI.create.mockRejectedValue({
      response: { data: { error: 'open_opportunity_restricted' } },
    });
    const { wrapper } = render();
    await flushPromises();
    expect(wrapper.text()).toContain('SALES_PIPELINE.PANEL.NONE');
    expect(wrapper.find('[data-testid="details"]').exists()).toBe(false);
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      'SALES_PIPELINE.OPEN_RESTRICTED'
    );
    expect(wrapper.find('[data-testid="details"]').exists()).toBe(false);
  });
  it('creates using the public conversation ID and reloads after the documented conflict', async () => {
    OpportunitiesAPI.create.mockRejectedValue({
      response: { data: { error: 'open_opportunity_exists' } },
    });
    const { wrapper } = render();
    await flushPromises();
    const record = { id: 90, status: 'open', contact: { id: 31 } };
    OpportunitiesAPI.getByContact.mockResolvedValue({
      data: { payload: [record] },
    });
    OpportunitiesAPI.show.mockResolvedValue({ data: record });
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(OpportunitiesAPI.create).toHaveBeenCalledWith({
      contact_id: 31,
      conversation_display_id: 7,
      assignee_id: null,
      amount: null,
    });
    expect(wrapper.get('[data-testid="details"]').text()).toBe('90');
    expect(
      OpportunitiesAPI.getByContact.mock.calls.filter(
        ([, params]) => params.status
      )
    ).toHaveLength(2);
  });
});

it('loads the sale after a slow catalog even if the conversation arrives first', async () => {
  let finishCatalog;
  SalesPipelineAPI.get.mockImplementationOnce(
    () =>
      new Promise(resolve => {
        finishCatalog = resolve;
      })
  );
  OpportunitiesAPI.getByContact.mockResolvedValue({
    data: { payload: [], meta: { count: 0 } },
  });
  const { wrapper } = render({ activated: false, pipelineLoaded: false });
  await wrapper.setProps({ contactView: true, contactId: 32 });
  const loading = wrapper.vm.load(true);
  await flushPromises();
  await wrapper.setProps({ conversationDisplayId: 99 });
  finishCatalog({
    data: {
      activated: true,
      stages: [],
      lost_reasons: [],
      settings: { reentry_days: 7 },
    },
  });
  await loading;
  await flushPromises();
  expect(OpportunitiesAPI.getByContact).toHaveBeenCalledWith(
    32,
    { status: 'open' },
    expect.any(Object)
  );
  wrapper.unmount();
});
