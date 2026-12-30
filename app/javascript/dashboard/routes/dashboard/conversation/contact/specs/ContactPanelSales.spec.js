import { vi } from 'vitest';
import { shallowMount } from '@vue/test-utils';
import { computed, reactive, ref } from 'vue';
import ContactPanel from '../../ContactPanel.vue';
import AccordionItem from 'dashboard/components/Accordion/AccordionItem.vue';

const currentAccountId = ref(1);
vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
  useTrack: vi.fn(),
}));
vi.mock('../ContactInfo.vue', () => ({ default: { template: '<div />' } }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountId: computed(() => currentAccountId.value),
    currentAccount: ref({}),
    isCloudFeatureEnabled: () => false,
  }),
}));
const sections = [
  'conversation_actions',
  'sales_opportunity',
  'conversation_participants',
  'previous_conversation',
  'contact_notes',
  'internal_tasks',
  'shared_files',
];
const salesEnabled = ref(true);
const state = reactive({
  opportunities: {
    pipelineLoaded: false,
    uiFlags: { isFetchingPipeline: false },
  },
  conversationWatchers: { records: {} },
  contactConversations: { records: {} },
  contactNotes: { records: {} },
  internalTasks: { conversationRecords: {} },
});
const senderId = ref(7);
const attachments = ref(null);
const dispatch = vi.fn(() => Promise.resolve());
const visible = ref([...sections]);
const activated = ref(false);
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    updateUISettings: vi.fn(),
    isContactSidebarItemOpen: key => key === 'is_sales_opportunity_open',
    conversationSidebarItemsOrder: ref(sections.map(name => ({ name }))),
    conversationSidebarVisibleItems: visible,
    toggleSidebarUIState: vi.fn(),
    isOnExpandedLayout: ref(true),
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ state, dispatch }),
  useMapGetter: key =>
    computed(
      () =>
        ({
          getCurrentAccountId: 1,
          getSelectedChatAttachments: attachments.value,
          getSelectedChatAttachmentsLoaded: attachments.value !== null,
          getSelectedChat: { meta: { sender: { id: senderId.value } } },
          'accounts/isFeatureEnabledonAccount': (_id, flag) =>
            flag === 'sales_pipeline' ? salesEnabled.value : true,
          'opportunities/isActivated': activated.value,
          'opportunities/getUIFlags': state.opportunities.uiFlags,
          'conversationMetadata/getConversationMetadata': () => ({}),
        })[key]
    ),
  useFunctionGetter: key =>
    computed(() =>
      key === 'contacts/getContactById'
        ? { id: senderId.value, name: 'Ana' }
        : { enabled: false }
    ),
}));

const mountPanel = () =>
  shallowMount(ContactPanel, {
    props: { conversationId: 9 },
    global: {
      mocks: { $t: key => key },
      stubs: {
        'woot-feature-toggle': true,
        ConversationOpportunityPanel: {
          name: 'ConversationOpportunityPanel',
          template: '<div data-testid="sale-panel" />',
        },
        SidebarActionsHeader: {
          template: '<div><slot name="actions" /></div>',
        },
        Draggable: {
          props: ['list'],
          template:
            '<div><slot v-for="element in list" name="item" :element="element" /></div>',
        },
      },
    },
  });

describe('ContactPanel sale gate', () => {
  beforeEach(() => {
    salesEnabled.value = true;
    activated.value = false;
    currentAccountId.value = 1;
    visible.value = [...sections];
    dispatch.mockClear();
    state.opportunities.pipelineLoaded = false;
    state.opportunities.uiFlags = { isFetchingPipeline: false };
  });
  it('loads the catalog even while hidden and inactive; only activation reveals the section', async () => {
    visible.value = sections.filter(name => name !== 'sales_opportunity');
    const wrapper = mountPanel();
    expect(dispatch).toHaveBeenCalledWith('opportunities/fetchPipeline', {
      accountId: 1,
    });
    expect(
      wrapper
        .findAllComponents(AccordionItem)
        .some(item => item.props('title') === 'SALES_PIPELINE.SALE')
    ).toBe(false);
    activated.value = true;
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .findAllComponents(AccordionItem)
        .some(item => item.props('title') === 'SALES_PIPELINE.SALE')
    ).toBe(false);
    visible.value = [...sections];
    await wrapper.vm.$nextTick();
    expect(
      wrapper
        .findAllComponents(AccordionItem)
        .find(item => item.props('title') === 'SALES_PIPELINE.SALE')
        .props('isOpen')
    ).toBe(true);
    expect(
      dispatch.mock.calls.filter(
        ([action]) => action === 'opportunities/fetchPipeline'
      )
    ).toHaveLength(1);
    wrapper.unmount();
  });
  it('never mounts or loads sales with the flag off', () => {
    salesEnabled.value = false;
    activated.value = true;
    const wrapper = mountPanel();
    expect(
      wrapper.findComponent({ name: 'ConversationOpportunityPanel' }).exists()
    ).toBe(false);
    expect(
      dispatch.mock.calls.some(([action]) =>
        action.startsWith('opportunities/')
      )
    ).toBe(false);
    wrapper.unmount();
  });
  it('does not refetch a loaded catalog when the parent remounts', () => {
    state.opportunities.pipelineLoaded = true;
    const wrapper = mountPanel();
    expect(
      dispatch.mock.calls.some(
        ([action]) => action === 'opportunities/fetchPipeline'
      )
    ).toBe(false);
    wrapper.unmount();
  });
  it('sets the account before loading each new catalog', async () => {
    const wrapper = mountPanel();
    currentAccountId.value = 2;
    await wrapper.vm.$nextTick();
    expect(
      dispatch.mock.calls.filter(([action]) =>
        action.startsWith('opportunities/')
      )
    ).toEqual([
      ['opportunities/setAccount', 1],
      ['opportunities/fetchPipeline', { accountId: 1 }],
      ['opportunities/setAccount', 2],
      ['opportunities/fetchPipeline', { accountId: 2 }],
    ]);
    wrapper.unmount();
  });
});
