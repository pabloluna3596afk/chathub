import { computed, reactive } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import LabelSuggestionSlot from './LabelSuggestionSlot.vue';
import LabelSuggestionChip from './LabelSuggestionChip.vue';

const mocks = vi.hoisted(() => ({ dispatch: vi.fn() }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: computed(() => ({
      settings: { label_suggestion_mode: 'all' },
    })),
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () =>
    computed(() => [{ id: 4, title: 'citas', color: '#1f93ff' }]),
  useStore: () => ({
    dispatch: (...args) => mocks.dispatch(...args),
    getters: { 'conversationLabels/getUIFlags': {} },
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/captain/labelSuggestions', () => ({
  default: { dismiss: vi.fn().mockResolvedValue() },
}));

const newChat = (extra = {}) =>
  reactive({
    id: 12,
    status: 'open',
    labels: [],
    label_suggestion: { label_id: 4 },
    ...extra,
  });
const global = { directives: { tooltip: {} } };
const chips = wrapper => wrapper.findAll('[data-testid$="suggestion-chip"]');

describe('LabelSuggestionSlot', () => {
  let chat;
  beforeEach(() => {
    chat = newChat();
    mocks.dispatch.mockReset().mockImplementation(async (type, payload) => {
      if (type === 'setLabelSuggestion') {
        chat.label_suggestion = payload.label_suggestion;
      }
    });
  });

  it.each(['accept', 'dismiss'])(
    'removes the header and details chips together on %s',
    async action => {
      const wrapper = mount(
        {
          components: { LabelSuggestionSlot },
          props: ['chat'],
          template:
            '<div><LabelSuggestionSlot :chat="chat" size="header" /><LabelSuggestionSlot :chat="chat" size="details" /></div>',
        },
        { props: { chat }, global }
      );
      expect(chips(wrapper)).toHaveLength(2);
      await wrapper
        .get(`[data-testid="label-suggestion-${action}"]`)
        .trigger('click');
      await flushPromises();
      // Both are playing the same leave transition at the same moment, and then both are gone.
      const leaving = chips(wrapper);
      expect(leaving).toHaveLength(2);
      leaving.forEach(chip =>
        expect(chip.classes()).toEqual(
          expect.arrayContaining(['opacity-0', 'motion-reduce:transition-none'])
        )
      );
      await vi.waitFor(() => expect(chips(wrapper)).toHaveLength(0));
    }
  );

  it('mounts nothing for a chat without a proposal, then animates its arrival', async () => {
    chat = newChat({ label_suggestion: null });
    const wrapper = mount(LabelSuggestionSlot, { props: { chat }, global });
    expect(wrapper.findComponent(LabelSuggestionChip).exists()).toBe(false);
    chat.label_suggestion = { label_id: 4 };
    await flushPromises();
    expect(wrapper.getComponent(LabelSuggestionChip).props('appear')).toBe(
      true
    );
  });

  it('does not replay the entrance of a list card, and drops the chip on another chat', async () => {
    const wrapper = mount(LabelSuggestionSlot, { props: { chat }, global });
    expect(wrapper.getComponent(LabelSuggestionChip).props('appear')).toBe(
      false
    );
    await wrapper.setProps({
      chat: newChat({ id: 13, label_suggestion: null }),
    });
    expect(wrapper.findComponent(LabelSuggestionChip).exists()).toBe(false);
  });
});
