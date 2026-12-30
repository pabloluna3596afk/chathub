import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import { defineComponent, h, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import ConversationOpportunityPanel from '../ConversationOpportunityPanel.vue';
import OpportunityDetails from '../OpportunityDetails.vue';
import LostReasonDialog from '../LostReasonDialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import opportunities from 'dashboard/store/modules/opportunities';
import OpportunitiesAPI from 'dashboard/api/opportunities';
import en from 'dashboard/i18n/locale/en';

vi.mock('dashboard/api/opportunities', () => ({
  default: {
    getByContact: vi.fn(),
    show: vi.fn(),
    create: vi.fn(),
    move: vi.fn(),
  },
}));

const stages = [
  { id: 1, name: 'New', kind: 'open' },
  { id: 2, name: 'Interested', kind: 'open' },
];
const saleA = {
  id: 101,
  contact: { id: 31 },
  status: 'open',
  source: 'manual',
  stage: stages[0],
  days_in_stage: 0,
  stage_changes: [],
};
const saleB = { ...saleA, id: 202, contact: { id: 32 } };
let wrapper;
const render = (keyed = true) => {
  const contactId = ref(31);
  const store = createStore({
    getters: { getCurrentUser: () => ({ accounts: [] }) },
    modules: {
      opportunities: {
        ...opportunities,
        state: {
          ...JSON.parse(JSON.stringify(opportunities.state)),
          accountId: 8,
          activated: true,
          pipelineLoaded: true,
          stages,
          lostReasons: [{ id: 7, name: 'Price' }],
          settings: { reentryDays: 7 },
        },
      },
      agents: {
        namespaced: true,
        getters: { getAgents: () => [] },
        actions: { get: () => {} },
      },
    },
  });
  wrapper = mount(
    defineComponent({
      setup: () => () =>
        h(ConversationOpportunityPanel, {
          key: keyed ? contactId.value : 'panel',
          accountId: 8,
          contactId: contactId.value,
          conversationDisplayId: contactId.value,
        }),
    }),
    {
      attachTo: document.body,
      global: {
        plugins: [
          store,
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
        stubs: { RouterLink: true },
      },
    }
  );
  return { store, contactId };
};

afterEach(() => {
  wrapper?.unmount();
  vi.restoreAllMocks();
});
beforeEach(() => {
  OpportunitiesAPI.getByContact.mockImplementation(id =>
    Promise.resolve({
      data: { payload: [id === 31 ? saleA : saleB], meta: { count: 1 } },
    })
  );
  OpportunitiesAPI.show.mockImplementation(id =>
    Promise.resolve({ data: id === 101 ? saleA : saleB })
  );
});

describe('conversation sale async integration', () => {
  it.each([
    [true, 'success'],
    [true, 'conflict'],
    [false, 'success'],
    [false, 'conflict'],
  ])(
    'ignores POST A after navigating to B (keyed=%s, %s)',
    async (keyed, outcome) => {
      let resolvePost;
      let rejectPost;
      OpportunitiesAPI.create.mockImplementation(
        () =>
          new Promise((resolve, reject) => {
            resolvePost = resolve;
            rejectPost = reject;
          })
      );
      OpportunitiesAPI.getByContact.mockImplementation(id =>
        Promise.resolve({
          data: {
            payload: id === 31 ? [] : [saleB],
            meta: { count: id === 31 ? 0 : 1 },
          },
        })
      );
      const { store, contactId } = render(keyed);
      await flushPromises();
      await wrapper
        .findAll('button')
        .find(button => button.text() === en.SALES_PIPELINE.CREATE)
        .trigger('click');
      expect(OpportunitiesAPI.create).toHaveBeenCalledOnce();
      contactId.value = 32;
      await flushPromises();
      const requestCount = OpportunitiesAPI.getByContact.mock.calls.length;
      if (outcome === 'success') resolvePost({ data: saleA });
      else
        rejectPost({
          response: { data: { error: 'open_opportunity_exists' } },
        });
      await flushPromises();
      expect(OpportunitiesAPI.getByContact).toHaveBeenCalledTimes(requestCount);
      expect(store.state.opportunities.currentContactId).toBe(32);
      expect(store.getters['opportunities/getConversationOpportunity'].id).toBe(
        202
      );
      expect(
        wrapper.getComponent(OpportunityDetails).props('opportunityId')
      ).toBe(202);
    }
  );

  it('keeps the same stepper DOM and keyboard focus through a deferred move and contact refresh', async () => {
    let resolveMove;
    let resolveRefresh;
    OpportunitiesAPI.move.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveMove = resolve;
        })
    );
    const { store } = render();
    await flushPromises();
    const details = wrapper.getComponent(OpportunityDetails).element;
    const radios = wrapper.findAll('[role="radio"]');
    radios[0].element.focus();
    await radios[0].trigger('keydown', { key: 'ArrowRight' });
    expect(OpportunitiesAPI.move).toHaveBeenCalledWith(101, {
      pipeline_stage_id: 2,
      reason: 'manual',
    });
    expect(document.activeElement).toBe(radios[1].element);
    expect(radios[1].attributes('aria-disabled')).toBe('true');
    expect(radios[1].element.disabled).toBe(false);
    OpportunitiesAPI.getByContact.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveRefresh = resolve;
        })
    );
    const moved = { ...saleA, stage: stages[1] };
    OpportunitiesAPI.show.mockResolvedValueOnce({ data: moved });
    resolveMove({ data: moved });
    await flushPromises();
    expect(store.state.opportunities.uiFlags.isFetchingRecord).toBe(true);
    expect(wrapper.getComponent(OpportunityDetails).element).toBe(details);
    expect(wrapper.findAll('[role="radio"]')[1].element).toBe(
      radios[1].element
    );
    expect(document.activeElement).toBe(radios[1].element);
    resolveRefresh({ data: { payload: [moved] } });
    await flushPromises();
    expect(
      wrapper.findAll('[role="radio"]')[1].attributes('aria-checked')
    ).toBe('true');
    expect(document.activeElement).toBe(radios[1].element);
    OpportunitiesAPI.move.mockResolvedValueOnce({ data: saleA });
    await radios[1].trigger('keydown', { key: 'ArrowLeft' });
    await flushPromises();
    expect(OpportunitiesAPI.move).toHaveBeenLastCalledWith(101, {
      pipeline_stage_id: 1,
      reason: 'manual',
    });
    expect(document.activeElement).toBe(radios[0].element);
  });

  it('keeps a loss dialog reason and note while Cable refreshes the same sale, but hides it on contact change', async () => {
    // jsdom lacks native dialog top-layer methods; the Dialog and all fields remain real.
    Object.defineProperty(HTMLDialogElement.prototype, 'showModal', {
      configurable: true,
      value() {
        this.setAttribute('open', '');
      },
    });
    Object.defineProperty(HTMLDialogElement.prototype, 'close', {
      configurable: true,
      value() {
        this.removeAttribute('open');
      },
    });
    const { store, contactId } = render();
    await flushPromises();
    await wrapper
      .findAll('button')
      .find(button => button.text() === en.SALES_PIPELINE.LOSE)
      .trigger('click');
    await flushPromises();
    const dialog = wrapper.getComponent(LostReasonDialog);
    const dialogInstance = dialog.vm.$.uid;
    const reasonButton = dialog
      .findAllComponents({ name: 'Button' })
      .find(button => button.props('label') === 'Price');
    await reasonButton.trigger('click');
    const note = dialog.getComponent(Input).get('input');
    await note.setValue('Keep this unfinished note');
    let resolveRefresh;
    OpportunitiesAPI.getByContact.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveRefresh = resolve;
        })
    );
    const refresh = store.dispatch('opportunities/handleUpdated', {
      account_id: 8,
      opportunity: { ...saleA, stage: stages[1] },
    });
    await flushPromises();
    expect(store.state.opportunities.uiFlags.isFetchingRecord).toBe(true);
    expect(wrapper.getComponent(LostReasonDialog).vm.$.uid).toBe(
      dialogInstance
    );
    expect(reasonButton.attributes('aria-pressed')).toBe('true');
    expect(note.element.value).toBe('Keep this unfinished note');
    resolveRefresh({ data: { payload: [saleA] } });
    await refresh;
    await flushPromises();
    expect(wrapper.getComponent(LostReasonDialog).vm.$.uid).toBe(
      dialogInstance
    );
    expect(reasonButton.attributes('aria-pressed')).toBe('true');
    expect(note.element.value).toBe('Keep this unfinished note');
    let resolveContactB;
    OpportunitiesAPI.getByContact.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveContactB = resolve;
        })
    );
    contactId.value = 32;
    await flushPromises();
    expect(wrapper.findComponent(OpportunityDetails).exists()).toBe(false);
    expect(
      store.getters['opportunities/getConversationOpportunity']
    ).toBeNull();
    resolveContactB({ data: { payload: [saleB] } });
    await flushPromises();
    expect(
      wrapper.getComponent(OpportunityDetails).props('opportunityId')
    ).toBe(202);
    expect(wrapper.findComponent(LostReasonDialog).exists()).toBe(false);
  });
});
