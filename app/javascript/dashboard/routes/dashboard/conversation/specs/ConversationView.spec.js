import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import ConversationView from '../ConversationView.vue';

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: {},
    updateUISettings: vi.fn(),
    isOnExpandedLayout: false,
  }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: { value: 1 } }),
}));
vi.mock('dashboard/composables/useConversationFileDrop', () => ({
  provideConversationFileDrop: vi.fn(),
}));

const stub = name => ({ name, template: '<div />' });

describe('ConversationView', () => {
  it('selects a conversation from the store list when one is opened', async () => {
    const setActiveChat = vi.fn().mockResolvedValue();
    const store = createStore({
      getters: {
        getAllConversations: () => [{ id: 1 }, { id: 2 }],
        getSelectedChat: () => ({}),
      },
      actions: {
        setActiveChat,
        setActiveInbox: vi.fn(),
        clearSelectedState: vi.fn(),
        getConversation: vi.fn(),
        'agents/get': vi.fn(),
        'portals/index': vi.fn(),
      },
    });
    const wrapper = mount(ConversationView, {
      props: { conversationId: 2 },
      global: {
        plugins: [store],
        mocks: { $route: { query: {} } },
        stubs: {
          ChatList: stub('ChatList'),
          ConversationBox: stub('ConversationBox'),
          CmdBarConversationSnooze: stub('Snooze'),
          SidepanelSwitch: stub('SidepanelSwitch'),
          ConversationSidebar: stub('ConversationSidebar'),
        },
      },
    });
    await flushPromises();

    expect(Array.isArray(wrapper.vm.chatList)).toBe(true);
    expect(setActiveChat).toHaveBeenCalledOnce();
    expect(setActiveChat.mock.calls[0][1].data).toEqual({ id: 2 });
  });
});
