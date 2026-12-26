import { nextTick, ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ConversationAPI from 'dashboard/api/inbox/conversation';
import messages from 'dashboard/i18n/locale/en/conversation.json';
import { useAlert } from 'dashboard/composables';
import { provideMessageContext } from '../../provider.js';
import {
  MAX_AUDIOS_PER_OPENING,
  VISIBLE_BEFORE_READING_MS,
  provideAutomaticAudioQueue,
} from '../../useAutomaticAudio';
import AudioChip from '../Audio.vue';

vi.mock('dashboard/api/inbox/conversation', () => ({
  default: { transcribeAudio: vi.fn(), reviewAudio: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: name => ref(name === 'getSelectedChat' ? {} : []),
}));

const BUTTON = 'button[aria-label="Transcribe with Copilot"]';
const audio = (id, changes = {}) => ({
  id,
  dataUrl: 'http://localhost/audio.ogg',
  duration: 40,
  audioAutomatic: true,
  transcriptionQuota: { available: true, units: 2 },
  audioReviewQuota: { available: true, eligible: true, units: 2 },
  ...changes,
});

describe('Automatic audio transcription', () => {
  let observers;
  let tab;
  let wrapper;

  const show = isIntersecting => {
    observers.forEach(callback => callback([{ isIntersecting }]));
    return nextTick();
  };
  const mountChat = (attachments, { isConversation = true } = {}) => {
    const conversationId = ref(42);
    const Provider = {
      setup() {
        provideMessageContext({ attachments: ref([]), conversationId });
        if (isConversation)
          provideAutomaticAudioQueue(conversationId, ref(null));
      },
      template: '<div><slot /></div>',
    };
    wrapper = mount(
      {
        components: { AudioChip, Provider },
        data: () => ({ attachments }),
        template:
          '<Provider><AudioChip v-for="item in attachments" :key="item.id" :attachment="item" /></Provider>',
      },
      {
        global: {
          plugins: [
            createI18n({
              legacy: false,
              locale: 'en',
              messages: { en: { ...messages, CONVERSATION: messages } },
            }),
          ],
          stubs: { Icon: true },
          directives: { tooltip: () => {} },
        },
      }
    );
    return { conversationId };
  };
  const wait = async (ms = VISIBLE_BEFORE_READING_MS) => {
    await vi.advanceTimersByTimeAsync(ms);
    await flushPromises();
  };

  beforeEach(() => {
    vi.useFakeTimers();
    vi.clearAllMocks();
    observers = new Set();
    tab = vi.spyOn(document, 'visibilityState', 'get');
    tab.mockReturnValue('visible');
    vi.stubGlobal(
      'IntersectionObserver',
      class {
        constructor(callback) {
          this.callback = callback;
        }

        observe() {
          observers.add(this.callback);
        }

        disconnect() {
          observers.delete(this.callback);
        }
      }
    );
    ConversationAPI.transcribeAudio.mockImplementation(({ attachmentId }) =>
      Promise.resolve({
        data: { status: 'processing', request_id: `r${attachmentId}` },
      })
    );
  });
  afterEach(() => {
    wrapper?.unmount();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
    vi.useRealTimers();
  });

  it('reads a short audio after it stays on screen, quietly and without a button', async () => {
    mountChat([audio(1)]);
    await nextTick();
    expect(wrapper.find(BUTTON).exists()).toBe(false);
    await show(true);
    await wait(VISIBLE_BEFORE_READING_MS - 100);
    expect(ConversationAPI.transcribeAudio).not.toHaveBeenCalled();
    await wait(100);

    expect(ConversationAPI.transcribeAudio).toHaveBeenCalledExactlyOnceWith({
      conversationId: 42,
      attachmentId: 1,
      automatic: true,
    });
    expect(ConversationAPI.reviewAudio).not.toHaveBeenCalled();
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
    expect(
      wrapper.find('[data-automatic-audio] .copilot-listening').exists()
    ).toBe(true);

    await wrapper.setData({
      attachments: [
        audio(1, { transcribedText: 'Hello there', audioAutomatic: false }),
      ],
    });
    expect(wrapper.text()).toContain('Hello there');
    expect(wrapper.find('.review-arrival').exists()).toBe(true);
    expect(wrapper.find('[data-audio-tools]').exists()).toBe(false);
  });

  it('does not read an audio that only passes by', async () => {
    mountChat([audio(1)]);
    await nextTick();
    await show(true);
    await wait(1000);
    await show(false);
    await wait(5000);
    expect(ConversationAPI.transcribeAudio).not.toHaveBeenCalled();
  });

  it('waits until the browser tab is active', async () => {
    tab.mockReturnValue('hidden');
    mountChat([audio(1)]);
    await nextTick();
    await show(true);
    await wait(5000);
    expect(ConversationAPI.transcribeAudio).not.toHaveBeenCalled();
    tab.mockReturnValue('visible');
    document.dispatchEvent(new Event('visibilitychange'));
    await nextTick();
    await wait();
    expect(ConversationAPI.transcribeAudio).toHaveBeenCalledOnce();
  });

  it('never reads alone outside the open conversation or when the server does not allow it', async () => {
    mountChat([audio(1)], { isConversation: false });
    await nextTick();
    await show(true);
    await wait(5000);
    expect(wrapper.find(BUTTON).exists()).toBe(true);
    wrapper.unmount();

    mountChat([audio(1, { audioAutomatic: false })]);
    await nextTick();
    await show(true);
    await wait(5000);
    expect(wrapper.find(BUTTON).exists()).toBe(true);
    expect(ConversationAPI.transcribeAudio).not.toHaveBeenCalled();
  });

  it('reads one after another and stops at the limit, leaving the button', async () => {
    const total = MAX_AUDIOS_PER_OPENING + 1;
    const ids = Array.from({ length: total }, (_, index) => index + 1);
    mountChat(ids.map(id => audio(id)));
    await nextTick();
    await show(true);
    await wait();
    expect(ConversationAPI.transcribeAudio).toHaveBeenCalledTimes(1);

    const finish = async done => {
      await wrapper.setData({
        attachments: ids.map(id =>
          id <= done
            ? audio(id, { transcribedText: 'Text', audioAutomatic: false })
            : audio(id)
        ),
      });
      await wait();
    };
    await ids.reduce(async (previous, id) => {
      await previous;
      await finish(id);
      expect(ConversationAPI.transcribeAudio).toHaveBeenCalledTimes(
        Math.min(id + 1, MAX_AUDIOS_PER_OPENING)
      );
      if (id === MAX_AUDIOS_PER_OPENING)
        expect(wrapper.findAll(BUTTON)).toHaveLength(1);
    }, Promise.resolve());
  });

  it('leaves the button without an alert when the server refuses or fails', async () => {
    ConversationAPI.transcribeAudio.mockRejectedValueOnce(new Error('422'));
    mountChat([audio(1), audio(2)]);
    await nextTick();
    await show(true);
    await wait();
    expect(wrapper.findAll(BUTTON)).toHaveLength(1);
    // The next one still gets its turn, and fails later in the background.
    expect(ConversationAPI.transcribeAudio).toHaveBeenCalledTimes(2);
    await wrapper.setData({
      attachments: [
        audio(1),
        audio(2, {
          audioAutomatic: false,
          audioWork: {
            transcription: { id: 'r2', status: 'failed', automatic: true },
          },
        }),
      ],
    });
    await flushPromises();
    expect(wrapper.findAll(BUTTON)).toHaveLength(2);
    expect(useAlert).not.toHaveBeenCalled();
  });

  it('shows the same quiet wait when a teammate opened it first', async () => {
    mountChat([
      audio(1, {
        audioWork: {
          transcription: { id: 'other', status: 'processing', automatic: true },
        },
      }),
    ]);
    await nextTick();
    await show(true);
    await wait(5000);
    expect(
      wrapper.find('[data-automatic-audio] .copilot-listening').exists()
    ).toBe(true);
    expect(ConversationAPI.transcribeAudio).not.toHaveBeenCalled();
  });
});
