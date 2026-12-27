import { shallowMount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { nextTick } from 'vue';
import ChatList from '../ChatList.vue';
import ChatListHeader from '../ChatListHeader.vue';
import ChatTypeTabs from '../widgets/ChatTypeTabs.vue';
import {
  resolutionRequest,
  finishResolutionRequest,
} from 'dashboard/composables/useResolutionRequest';

const { route, push } = vi.hoisted(() => ({
  route: { params: {}, query: {}, name: 'conversation_ai' },
  push: vi.fn(),
}));

vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => route,
  useRouter: () => ({ push }),
}));
vi.mock('vue-i18n', async importOriginal => ({
  ...(await importOriginal()),
  useI18n: () => ({ t: key => key }),
}));

const SAVED = { status: 'resolved', order_by: 'last_activity_at_desc' };

const mountList = async (
  permissions = ['administrator'],
  props = {},
  stats = {}
) => {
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
      captainWaitingCount: 3,
      ...stats,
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
    // Like the real store: a Captain tab nobody has loaded has no page yet.
    'conversationPage/getCurrentPageFilter': key =>
      key.startsWith('captain_') ? undefined : 0,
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
    const { status, assigneeType, captainTab } =
      updateChatListFilters.mock.lastCall[0];
    return { status, assigneeType, captainTab };
  };
  const requestedPages = () =>
    updateChatListFilters.mock.calls.map(([filters]) => filters.page);
  return { wrapper, requested, requestedPages };
};

const tabKeys = wrapper =>
  wrapper
    .findComponent(ChatTypeTabs)
    .props('items')
    .map(({ key }) => key);

describe('ChatList in the Captain view', () => {
  beforeEach(() => {
    route.query = {};
  });

  it('opens an unopened conversation and queues its resolution for the header', async () => {
    const { wrapper } = await mountList();
    wrapper.vm.$.provides.updateConversationStatus(42, 'resolved');
    expect(resolutionRequest.value.conversationId).toBe(42);
    expect(push).toHaveBeenCalled();
    finishResolutionRequest(false);
    wrapper.unmount();
  });

  it('opens on Passed, the urgent one, and not on the saved status', async () => {
    const { wrapper, requested } = await mountList();

    expect(requested()).toEqual({
      status: 'all',
      assigneeType: 'all',
      captainTab: 'passed',
    });
    expect(wrapper.findComponent(ChatTypeTabs).props('activeTab')).toBe(
      'captain_passed'
    );
  });

  it('asks for page 1, never NaN, in every tab', async () => {
    // More than one page of conversations, so the page really comes from the counter.
    const { wrapper, requestedPages } = await mountList(
      ['administrator'],
      {},
      { aiCount: 80, captainWaitingCount: 80 }
    );

    // eslint-disable-next-line no-restricted-syntax
    for (const tab of [
      'captain_now',
      'captain_resolved',
      'captain_all',
      'captain_passed',
    ]) {
      wrapper.findComponent(ChatTypeTabs).vm.$emit('chatTabChange', tab);
      // eslint-disable-next-line no-await-in-loop
      await nextTick();
    }

    expect(requestedPages().length).toBeGreaterThan(4);
    expect(new Set(requestedPages())).toEqual(new Set([1]));
  });

  it('has the four tabs in order, with a red number only on Passed and no number on Resolved and All', async () => {
    const { wrapper } = await mountList();
    const items = wrapper.findComponent(ChatTypeTabs).props('items');

    expect(tabKeys(wrapper)).toEqual([
      'captain_passed',
      'captain_now',
      'captain_resolved',
      'captain_all',
    ]);
    expect(items[0]).toMatchObject({ count: 3, tone: 'urgent' });
    expect(items[1]).toMatchObject({ count: 1 });
    expect(items[2].showCount).toBe(false);
    expect(items[3].showCount).toBe(false);
  });

  it('shows the status filter only in All', async () => {
    const { wrapper, requested } = await mountList();
    const header = () => wrapper.findComponent(ChatListHeader);
    const tabs = () => wrapper.findComponent(ChatTypeTabs);

    // eslint-disable-next-line no-restricted-syntax
    for (const tab of ['captain_passed', 'captain_now', 'captain_resolved']) {
      tabs().vm.$emit('chatTabChange', tab);
      // eslint-disable-next-line no-await-in-loop
      await nextTick();
      expect(header().props('hideStatusControls')).toBe(true);
      expect(requested().status).toBe('all');
    }

    tabs().vm.$emit('chatTabChange', 'captain_all');
    await nextTick();
    expect(header().props('hideStatusControls')).toBe(false);
    header().vm.$emit('basicFilterChange', 'resolved', 'status');
    await nextTick();
    expect(requested()).toEqual({
      status: 'resolved',
      assigneeType: 'all',
      captainTab: 'all',
    });
  });

  it('keeps its own tab and status, and forgets them on the way out', async () => {
    const { wrapper, requested } = await mountList();

    wrapper
      .findComponent(ChatTypeTabs)
      .vm.$emit('chatTabChange', 'captain_all');
    await nextTick();
    wrapper
      .findComponent(ChatListHeader)
      .vm.$emit('basicFilterChange', 'open', 'status');
    await nextTick();
    expect(requested()).toEqual({
      status: 'open',
      assigneeType: 'all',
      captainTab: 'all',
    });

    await wrapper.setProps({ conversationType: '' });
    expect(requested()).toEqual({
      status: 'resolved',
      assigneeType: 'me',
      captainTab: undefined,
    });

    await wrapper.setProps({ conversationType: 'captain' });
    expect(requested()).toEqual({
      status: 'all',
      assigneeType: 'all',
      captainTab: 'passed',
    });
  });

  it('follows the filters of a link in the other views, not in this one', async () => {
    route.query = { status: 'all', assignee_type: 'all' };
    const general = await mountList(['administrator'], {
      conversationType: '',
    });
    expect(general.requested()).toMatchObject({
      status: 'all',
      assigneeType: 'all',
    });
  });

  it('shows the same four tabs to a role without the "all" assignee tab', async () => {
    const { wrapper } = await mountList(['conversation_unassigned_manage']);

    expect(tabKeys(wrapper)).toHaveLength(4);
  });
});
