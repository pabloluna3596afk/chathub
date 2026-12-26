import { computed } from 'vue';
import { shallowMount } from '@vue/test-utils';
import ConversationHeader from '../ConversationHeader.vue';
import LabelSuggestionSlot from 'dashboard/components-next/Conversation/LabelSuggestionSlot.vue';

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: {}, name: 'conversation' }),
}));
vi.mock('dashboard/composables/useInbox', () => ({
  useInbox: () => ({
    isAWebWidgetInbox: computed(() => false),
    inbox: computed(() => ({ id: 1, name: 'Support' })),
  }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: computed(() => ({})),
    updateUISettings: vi.fn(),
  }),
}));

describe('ConversationHeader label suggestion', () => {
  it('does not show the proposal: it lives in the chat, the list and the details', async () => {
    vi.stubGlobal(
      'ResizeObserver',
      class {
        observe = vi.fn();

        disconnect = vi.fn();
      }
    );
    Object.defineProperty(document, 'fonts', {
      configurable: true,
      value: { ready: Promise.resolve() },
    });
    const chat = {
      id: 12,
      status: 'open',
      labels: [],
      label_suggestion: { label_id: 4 },
      meta: { sender: { id: 1 } },
    };
    const wrapper = shallowMount(ConversationHeader, {
      props: { chat },
      global: {
        provide: {
          store: {
            getters: {
              getSelectedChat: chat,
              getCurrentAccountId: 1,
              'contacts/getContact': () => ({ id: 1, name: 'Jane Doe' }),
            },
          },
        },
      },
    });

    expect(wrapper.findComponent(LabelSuggestionSlot).exists()).toBe(false);
    expect(wrapper.html()).not.toContain('label-suggestion');
    wrapper.unmount();
    vi.unstubAllGlobals();
  });
});
