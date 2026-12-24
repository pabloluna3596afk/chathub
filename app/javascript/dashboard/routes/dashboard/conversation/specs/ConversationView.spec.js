import { mount, shallowMount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import ConversationView from '../ConversationView.vue';

const openSalePanel = vi.hoisted(() => vi.fn());

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: {},
    updateUISettings: vi.fn(),
    openSalePanel,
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

  it.each([
    ['sale', 1],
    [undefined, 0],
  ])('opens the sale panel for links with panel=%s', (panel, calls) => {
    openSalePanel.mockClear();
    const wrapper = shallowMount(ConversationView, {
      props: { conversationId: 1 },
      global: {
        mocks: {
          $store: {
            getters: { getAllConversations: [], getSelectedChat: {} },
            dispatch: vi.fn().mockResolvedValue(),
          },
          $route: { query: { panel } },
        },
      },
    });
    expect(openSalePanel).toHaveBeenCalledTimes(calls);
    wrapper.unmount();
  });
});
