import { nextTick, reactive } from 'vue';
import { shallowMount } from '@vue/test-utils';
import ConversationCard from '../ConversationCard.vue';
import CardLabels from '../conversationCardComponents/CardLabels.vue';
import LabelSuggestionSlot from 'dashboard/components-next/Conversation/LabelSuggestionSlot.vue';

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({
    getters: {
      'bulkActions/getSelectedConversationIds': [],
      'conversationTypingStatus/getUserList': () => [],
    },
  }),
  useMapGetter: () => ({ value: [] }),
}));
vi.mock('dashboard/composables/useCaptainState', () => ({
  useCaptainState: () => ({
    showAssistantAvatar: { value: false },
    assistant: { value: null },
    ringClass: { value: '' },
    tooltip: { value: '' },
    isEscalated: false,
  }),
}));

describe('ConversationCard label suggestion', () => {
  it('puts the proposal in the labels row and keeps that row while it leaves', async () => {
    const chat = reactive({
      id: 12,
      status: 'open',
      labels: [],
      messages: [],
      meta: {},
      label_suggestion: { label_id: 4 },
    });
    const wrapper = shallowMount(ConversationCard, {
      props: { chat, currentContact: { name: 'Jane Doe' } },
      global: {
        stubs: { CardLabels: false },
        mocks: { $t: key => key },
        directives: { tooltip: {}, resize: {} },
      },
    });
    const row = wrapper.getComponent(CardLabels);
    expect(row.findComponent(LabelSuggestionSlot).exists()).toBe(true);
    // It does not take room away from real labels the way the SLA pill does.
    expect(row.vm.$slots.before).toBeUndefined();
    chat.label_suggestion = null;
    await nextTick();
    expect(row.findComponent(LabelSuggestionSlot).exists()).toBe(true);
  });
});
