import { shallowMount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { nextTick } from 'vue';
import ChatList from '../ChatList.vue';
import ChatListHeader from '../ChatListHeader.vue';
import ChatTypeTabs from '../widgets/ChatTypeTabs.vue';

const { route } = vi.hoisted(() => ({
  route: { params: {}, query: {}, name: 'conversation_ai' },
}));

vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => ({ push: vi.fn() }),
}));
vi.mock('vue-i18n', async importOriginal => ({
  ...(await importOriginal()),
  useI18n: () => ({ t: key => key }),
}));

const SAVED = { status: 'resolved', order_by: 'last_activity_at_desc' };

const mountList = async (permissions = ['administrator'], props = {}) => {
  const updateChatListFilters = vi.fn();
  const values = {
    getUISettings: { conversations_filter_by: SAVED },
    getCurrentUser: {
      id: 7,
      name: 'Ana',
      accounts: [{ id: 1, role: permissions[0], permissions }],
    },
    getCurrentUserID: 7,
    getCurrentAccountId: 1,
    getConversationSortOptions: ['last_activity_at_desc'],
    'accounts/getUIFlags': {},
    getFilteredConversations: [],
    getMineChats: () => [],
    getAllStatusChats: () => [],
    getUnAssignedChats: () => [],
    getParticipatingChats: () => [],
    getChatListLoadingStatus: false,
    getSelectedInbox: null,
    'conversationStats/getStats': {
      mineCount: 1,
      unAssignedCount: 2,
      allCount: 5,
      aiCount: 1,
    },
    getAppliedConversationFiltersV2: [],
    getAppliedConversationFilters: [],
    getAppliedContactFilter: null,
    getAppliedConversationFiltersQuery: [],
    'customViews/getConversationCustomViews': [],
    'customViews/getActiveFolderContactId': null,
    'agents/getAgents': [],
    'teams/getTeams': [],
    'teams/getTeam': () => ({}),
    'inboxes/getInboxes': [],
    'inboxes/getInbox': () => ({}),
    'campaigns/getAllCampaigns': [],
    'labels/getLabels': [],
    'contacts/getContact': () => ({}),
    'inboxAssignableAgents/getAssignableAgents': () => [],
    getConversationById: () => ({}),
    'conversationPage/getCurrentPageFilter': () => 0,
    'conversationPage/getHasEndReached': () => false,
    'attributes/getAttributesByModel': () => [],
    'bulkActions/getSelectedConversationIds': [],
  };
  const store = createStore({
    getters: Object.fromEntries(
      Object.entries(values).map(([key, value]) => [key, () => value])
    ),
  });
  store.dispatch = vi.fn((action, payload) => {
    if (action === 'updateChatListFilters') updateChatListFilters(payload);
    return Promise.resolve();
  });
  const wrapper = shallowMount(ChatList, {
    props: { conversationType: 'captain', ...props },
    global: { plugins: [store], mocks: { $t: key => key } },
  });
  await flushPromises();
  const requested = () => {
    const { status, assigneeType } = updateChatListFilters.mock.lastCall[0];
    return { status, assigneeType };
  };
  return { wrapper, requested };
};

describe('ChatList in the Captain view', () => {
  beforeEach(() => {
    route.query = {};
  });

  it('opens on every status and assignee, not on the saved status', async () => {
    const { wrapper, requested } = await mountList();

    expect(requested()).toEqual({ status: 'all', assigneeType: 'all' });
    expect(wrapper.findComponent(ChatTypeTabs).props('activeTab')).toBe('all');
    expect(wrapper.findComponent(ChatListHeader).props('activeStatus')).toBe(
      'all'
    );
  });

  it('keeps its own status and tab, and forgets them on the way out', async () => {
    const { wrapper, requested } = await mountList();

    wrapper
      .findComponent(ChatListHeader)
      .vm.$emit('basicFilterChange', 'open', 'status');
    wrapper.findComponent(ChatTypeTabs).vm.$emit('chatTabChange', 'unassigned');
    await nextTick();
    expect(requested()).toEqual({ status: 'open', assigneeType: 'unassigned' });

    await wrapper.setProps({ conversationType: '' });
    expect(requested()).toEqual({ status: 'resolved', assigneeType: 'me' });

    await wrapper.setProps({ conversationType: 'captain' });
    expect(requested()).toEqual({ status: 'all', assigneeType: 'all' });
  });

  it('follows the filters of a link in the view it opens', async () => {
    route.query = { status: 'resolved', assignee_type: 'me' };
    const captain = await mountList();
    expect(captain.requested()).toEqual({
      status: 'resolved',
      assigneeType: 'me',
    });

    route.query = { status: 'all', assignee_type: 'all' };
    const general = await mountList(['administrator'], {
      conversationType: '',
    });
    expect(general.requested()).toEqual({ status: 'all', assigneeType: 'all' });
  });

  it('lists everything without tabs for a role that has no "all" tab', async () => {
    const { wrapper, requested } = await mountList([
      'conversation_unassigned_manage',
    ]);

    expect(wrapper.findComponent(ChatTypeTabs).exists()).toBe(false);
    expect(requested()).toEqual({ status: 'all', assigneeType: 'all' });
  });
});
