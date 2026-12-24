import { defineComponent, ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { useConversationHoverPreview } from '../useConversationHoverPreview';
import ConversationAPI from 'dashboard/api/conversations';

vi.mock('dashboard/api/conversations', () => ({
  default: { getPreview: vi.fn() },
}));
vi.mock('@vueuse/core', async original => ({
  ...(await original()),
  useMediaQuery: () => ref(true),
}));

describe('conversation hover preview', () => {
  let wrapper;
  let preview;
  let conversations;
  let disabled;
  const last = {
    id: 20,
    content: 'Latest customer message',
    created_at: 100,
    message_type: 0,
  };

  const pointer = (
    index,
    type = 'pointerover',
    relatedTarget = null,
    pointerType = 'mouse'
  ) => {
    const event = new MouseEvent(type, { bubbles: true, relatedTarget });
    Object.defineProperty(event, 'pointerType', { value: pointerType });
    wrapper
      .findAll('[data-conversation-preview-id]')
      [index].element.dispatchEvent(event);
  };

  beforeEach(() => {
    vi.useFakeTimers();
    vi.clearAllMocks();
    ConversationAPI.getPreview.mockResolvedValue({
      data: { payload: [{ ...last, id: 18 }, { ...last, id: 19 }, last] },
    });
    conversations = ref([
      { id: 1, messages: [], last_non_activity_message: last, unread_count: 3 },
      {
        id: 2,
        messages: [],
        last_non_activity_message: { ...last, id: 30 },
        unread_count: 1,
      },
    ]);
    disabled = ref(false);
    wrapper = mount(
      defineComponent({
        setup() {
          const list = ref(null);
          preview = useConversationHoverPreview(list, conversations, disabled);
          return { list };
        },
        template:
          '<div ref="list"><button data-conversation-preview-id="1">First</button><button data-conversation-preview-id="2">Second</button></div>',
      }),
      { attachTo: document.body }
    );
    vi.spyOn(wrapper.element, 'getBoundingClientRect').mockReturnValue({
      right: 300,
    });
    Object.defineProperty(window, 'innerWidth', {
      value: 1280,
      configurable: true,
    });
  });

  afterEach(() => {
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('waits 350ms and shows the list message before optional history arrives', async () => {
    ConversationAPI.getPreview.mockReturnValue(new Promise(() => {}));
    pointer(0);
    await vi.advanceTimersByTimeAsync(349);
    expect(preview.conversation.value).toBeUndefined();
    await vi.advanceTimersByTimeAsync(1);
    expect(preview.messages.value).toEqual([last]);
    expect(ConversationAPI.getPreview).toHaveBeenCalledTimes(1);
  });

  it('switches after 120ms, not before, and avoids a request for one unread message', async () => {
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    pointer(1, 'pointerover', wrapper.find('button').element);
    await vi.advanceTimersByTimeAsync(119);
    expect(preview.conversation.value.id).toBe(1);
    await vi.advanceTimersByTimeAsync(1);
    expect(preview.conversation.value.id).toBe(2);
    expect(ConversationAPI.getPreview).toHaveBeenCalledTimes(1);
  });

  it('closes over a channel tooltip, cancels its pending preview and resumes on the row', async () => {
    const row = wrapper.find('button').element;
    const channel = document.createElement('span');
    channel.dataset.conversationChannel = '';
    row.appendChild(channel);
    pointer(0);
    const enter = new MouseEvent('pointerover', {
      bubbles: true,
      relatedTarget: row,
    });
    Object.defineProperty(enter, 'pointerType', { value: 'mouse' });
    channel.dispatchEvent(enter);
    await vi.advanceTimersByTimeAsync(400);
    expect(preview.conversation.value).toBeUndefined();
    expect(ConversationAPI.getPreview).not.toHaveBeenCalled();

    pointer(0, 'pointerover', channel);
    await vi.advanceTimersByTimeAsync(350);
    expect(preview.conversation.value.id).toBe(1);
    channel.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    expect(preview.conversation.value).toBeUndefined();
  });

  it('caches history briefly and invalidates it on a new last message', async () => {
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    preview.hide();
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    expect(ConversationAPI.getPreview).toHaveBeenCalledTimes(1);
    conversations.value[0].last_non_activity_message = { ...last, id: 21 };
    await flushPromises();
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    expect(ConversationAPI.getPreview).toHaveBeenCalledTimes(2);
  });

  it('aborts history and closes on Escape without changing read state', async () => {
    ConversationAPI.getPreview.mockReturnValue(new Promise(() => {}));
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    const signal = ConversationAPI.getPreview.mock.calls[0][1];
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    expect(signal.aborted).toBe(true);
    expect(preview.row.value).toBeNull();
    expect(conversations.value[0].unread_count).toBe(3);
    expect(
      wrapper.find('button').attributes('aria-describedby')
    ).toBeUndefined();
  });

  it.each(['scroll', 'pointerdown', 'contextmenu', 'dragenter', 'click'])(
    'closes on %s',
    async type => {
      pointer(0);
      await vi.advanceTimersByTimeAsync(350);
      wrapper.element.dispatchEvent(new Event(type, { bubbles: true }));
      expect(preview.row.value).toBeNull();
    }
  );

  it('shows on keyboard focus and closes when selection mode starts', async () => {
    wrapper
      .find('button')
      .element.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    await vi.advanceTimersByTimeAsync(0);
    expect(preview.conversation.value.id).toBe(1);
    disabled.value = true;
    await flushPromises();
    expect(preview.row.value).toBeNull();
  });

  it('ignores touch pointers and leaves no card when there is no room beside the list', async () => {
    pointer(0, 'pointerover', null, 'touch');
    await vi.advanceTimersByTimeAsync(350);
    expect(preview.row.value).toBeNull();
    Object.defineProperty(window, 'innerWidth', {
      value: 600,
      configurable: true,
    });
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    expect(preview.row.value).toBeNull();
  });

  it('shares cached history with touch preview and keeps it open while its messages scroll', async () => {
    pointer(0);
    await vi.advanceTimersByTimeAsync(350);
    preview.hide();
    Object.defineProperty(window, 'innerWidth', {
      value: 390,
      configurable: true,
    });
    await preview.showTouch(wrapper.find('button').element);
    expect(preview.mode.value).toBe('touch');
    expect(preview.messages.value).toHaveLength(3);
    expect(ConversationAPI.getPreview).toHaveBeenCalledTimes(1);
    window.dispatchEvent(new Event('scroll'));
    window.dispatchEvent(new Event('resize'));
    wrapper.element.dispatchEvent(
      new MouseEvent('contextmenu', { bubbles: true })
    );
    expect(preview.row.value).not.toBeNull();
    disabled.value = true;
    await flushPromises();
    expect(preview.row.value).toBeNull();
  });

  describe('when the row already says it all', () => {
    const hover = async () => {
      pointer(1);
      await vi.advanceTimersByTimeAsync(400);
      await flushPromises();
    };
    const addRowText = (scrollWidth, clientWidth) => {
      const text = document.createElement('span');
      text.dataset.messagePreview = '';
      Object.defineProperties(text, {
        scrollWidth: { value: scrollWidth },
        clientWidth: { value: clientWidth },
      });
      wrapper.findAll('[data-conversation-preview-id]')[1].element.append(text);
    };
    const setLast = message => {
      conversations.value[1].last_non_activity_message = {
        ...last,
        id: 30,
        ...message,
      };
    };

    it('stays closed for one message that fits in the row', async () => {
      addRowText(120, 120);
      await hover();
      expect(preview.row.value).toBeNull();
    });

    it('opens for one message that the row cuts', async () => {
      addRowText(400, 120);
      await hover();
      expect(preview.messages.value).toHaveLength(1);
    });

    it('stays closed for an audio without text', async () => {
      setLast({ content: null, attachments: [{ file_type: 'audio' }] });
      await hover();
      expect(preview.row.value).toBeNull();
    });

    it('opens for an audio with text', async () => {
      setLast({
        content: null,
        attachments: [{ file_type: 'audio', transcribed_text: 'Hello' }],
      });
      await hover();
      expect(preview.messages.value).toHaveLength(1);
    });

    it('still opens from the touch menu', async () => {
      addRowText(120, 120);
      preview.showTouch(
        wrapper.findAll('[data-conversation-preview-id]')[1].element
      );
      await flushPromises();
      expect(preview.messages.value).toHaveLength(1);
    });
  });
});
