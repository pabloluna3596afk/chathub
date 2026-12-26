import { computed } from 'vue';
import { shallowMount } from '@vue/test-utils';
import ConversationHeader from '../ConversationHeader.vue';
import LabelSuggestionChip from 'dashboard/components-next/Conversation/LabelSuggestionChip.vue';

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
  it('places the current chat proposal beside the contact, outside the contact button', async () => {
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
        stubs: { LabelSuggestionSlot: false },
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

    const suggestion = wrapper.getComponent(LabelSuggestionChip);
    expect(suggestion.props()).toMatchObject({ chat, size: 'header' });
    expect(suggestion.element.previousElementSibling).toBe(
      wrapper.get('[data-contact-header-trigger]').element
    );
    expect(suggestion.element.closest('button')).toBeNull();
    await wrapper.setProps({ chat: { ...chat, id: 99 } });
    expect(suggestion.props('chat').id).toBe(12);
    wrapper.unmount();
    vi.unstubAllGlobals();
  });
});
