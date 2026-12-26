import { shallowMount } from '@vue/test-utils';
import ConversationCardExpanded from './ConversationCardExpanded.vue';
import LabelSuggestionChip from '../LabelSuggestionChip.vue';

describe('ConversationCardExpanded label suggestion', () => {
  it('places the proposal in the labels area before the timestamp and forwards chat changes', async () => {
    const chat = {
      id: 12,
      status: 'open',
      labels: [],
      messages: [],
      label_suggestion: { label_id: 4 },
    };
    const wrapper = shallowMount(ConversationCardExpanded, {
      props: { chat, currentContact: { name: 'Jane Doe' } },
      global: { stubs: { LabelSuggestionSlot: false } },
    });

    const suggestion = wrapper.getComponent(LabelSuggestionChip);
    const timestamp = wrapper.getComponent({ name: 'TimeAgo' });
    expect(suggestion.props('chat')).toEqual(chat);
    expect(suggestion.element.parentElement).toBe(
      timestamp.element.parentElement.parentElement
    );
    expect(suggestion.element.nextElementSibling).toBe(
      timestamp.element.parentElement
    );
    await wrapper.setProps({ chat: { ...chat, label_suggestion: null } });
    // The chip stays mounted to animate out; it draws nothing without a proposal.
    expect(suggestion.props('chat').label_suggestion).toBeNull();
    wrapper.unmount();
  });
});
