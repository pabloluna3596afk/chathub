import { shallowMount } from '@vue/test-utils';
import { computed, ref } from 'vue';
import ConversationView from '../ConversationView.vue';

const layout = vi.hoisted(() => ({}));

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: layout.settings,
    updateUISettings: vi.fn(),
    openSalePanel: layout.openSalePanel,
    isOnExpandedLayout: computed(
      () => layout.settings.value.conversation_display_type === 'expanded'
    ),
  }),
}));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountId: ref(1) }),
}));

vi.mock('dashboard/composables/useConversationFileDrop', () => ({
  provideConversationFileDrop: vi.fn(),
}));

vi.mock('dashboard/components/ChatList.vue', () => ({
  default: {
    name: 'ChatList',
    props: ['isOnExpandedLayout', 'showConversationList'],
    template: '<div />',
  },
}));
vi.mock(
  'dashboard/components/widgets/conversation/ConversationBox.vue',
  () => ({ default: { name: 'ConversationBox', template: '<div />' } })
);
vi.mock(
  'dashboard/components/widgets/conversation/ConversationSidebar.vue',
  () => ({ default: { name: 'ConversationSidebar', template: '<div />' } })
);
vi.mock('dashboard/components-next/Conversation/SidepanelSwitch.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock(
  'dashboard/routes/dashboard/commands/CmdBarConversationSnooze.vue',
  () => ({ default: { template: '<div />' } })
);

describe('ConversationView layout preference', () => {
  it.each([
    ['sale', 1],
    [undefined, 0],
  ])('opens the sale panel for links with panel=%s', (panel, calls) => {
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
    expect(layout.openSalePanel).toHaveBeenCalledTimes(calls);
    wrapper.unmount();
  });

  beforeEach(() => {
    layout.openSalePanel = vi.fn();
    layout.settings = ref({
      conversation_display_type: 'condensed',
      is_contact_sidebar_open: true,
    });
  });

  it.each([
    ['condensed list with saved contact preference', 0, 'condensed', true],
    ['condensed thread with contact', 1, 'condensed', true],
    ['condensed thread without contact', 1, 'condensed', false],
    ['expanded list', 0, 'expanded', false],
    ['expanded thread with contact', 1, 'expanded', true],
    ['expanded thread without contact', 1, 'expanded', false],
  ])('%s', async (_name, conversationId, preference, contact) => {
    const expanded = preference === 'expanded';
    layout.settings.value = {
      conversation_display_type: preference,
      is_contact_sidebar_open: contact,
    };
    const currentChat = conversationId ? { id: conversationId } : {};
    const wrapper = shallowMount(ConversationView, {
      props: { conversationId },
      global: {
        mocks: {
          $store: {
            getters: {
              getAllConversations: conversationId ? [currentChat] : [],
              getSelectedChat: currentChat,
            },
            dispatch: vi.fn().mockResolvedValue(),
          },
          $route: { query: {} },
        },
      },
    });

    const list = wrapper.findComponent({ name: 'ChatList' });
    expect(list.props('isOnExpandedLayout')).toBe(expanded);
    expect(list.props('showConversationList')).toBe(
      !expanded || !conversationId
    );
    expect(wrapper.findComponent({ name: 'ConversationBox' }).exists()).toBe(
      !!conversationId || !expanded
    );

    layout.settings.value.conversation_display_type = expanded
      ? 'condensed'
      : 'expanded';
    await wrapper.vm.$nextTick();
    expect(list.props('isOnExpandedLayout')).toBe(!expanded);
    expect(list.props('showConversationList')).toBe(
      expanded || !conversationId
    );
    expect(wrapper.findComponent({ name: 'ConversationBox' }).exists()).toBe(
      !!conversationId || expanded
    );
    wrapper.unmount();
  });
});
