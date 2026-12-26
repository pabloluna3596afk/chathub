import { defineComponent, ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ConversationAPI from 'dashboard/api/inbox/conversation';
import messages from 'dashboard/i18n/locale/en/conversation.json';
import spanish from 'dashboard/i18n/locale/es/conversation.json';
import { useAlert } from 'dashboard/composables';
import { provideMessageContext } from '../../provider.js';
import AudioChip from '../Audio.vue';

vi.mock('dashboard/api/inbox/conversation', () => ({
  default: { transcribeAudio: vi.fn(), reviewAudio: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
const chat = vi.hoisted(() => ({ current: {} }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: name => ref(name === 'getSelectedChat' ? chat.current : []),
}));

const mountAudio = (
  attachment,
  { compactControls = false, locale = 'en' } = {}
) => {
  const Host = defineComponent({
    components: { AudioChip },
    setup() {
      provideMessageContext({
        attachments: ref([]),
        conversationId: ref(42),
      });
    },
    data: () => ({ attachment, compactControls }),
    template:
      '<AudioChip :attachment="attachment" :compact-controls="compactControls" />',
  });
  return mount(Host, {
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale,
          messages: {
            en: { ...messages, CONVERSATION: messages },
            es: { ...spanish, CONVERSATION: spanish },
          },
        }),
      ],
      stubs: { Icon: true },
      directives: { tooltip: () => {} },
    },
  });
};

describe('Audio transcription button', () => {
  beforeEach(() => vi.clearAllMocks());

  it('uses translation keys defined at the conversation locale root', () => {
    expect(messages.AUDIO_TRANSCRIPTION).toEqual(
      expect.objectContaining({
        BUTTON: expect.any(String),
        ERROR: expect.any(String),
        INSUFFICIENT: expect.any(String),
        PLAN_REQUIRED: expect.any(String),
        QUOTA_EXHAUSTED: expect.any(String),
      })
    );
  });

  it('renders an icon-only button with a transcription tooltip', () => {
    const wrapper = mountAudio({
      id: 8,
      dataUrl: 'http://localhost/audio.ogg',
      transcriptionQuota: { available: true, units: 1 },
    });
    const button = wrapper.get('button[aria-label="Transcribe audio"]');

    expect(button.text()).toBe('');
    expect(button.attributes('disabled')).toBeUndefined();
    expect(button.element.closest('[data-audio-tools]').parentElement).toBe(
      wrapper.get('audio + div > div').element
    );
    expect(button.classes()).toEqual(
      expect.arrayContaining(['p-0', 'border-0', 'size-8'])
    );
    expect(button.classes()).not.toContain('[@media(pointer:coarse)]:size-11');
    expect(button.html()).toContain('i-material-symbols-speech-to-text');
    expect(wrapper.find('[aria-hidden="true"]').exists()).toBe(false);
  });

  it('shows the total duration until playback advances', async () => {
    const duration = vi
      .spyOn(HTMLMediaElement.prototype, 'duration', 'get')
      .mockReturnValue(10);
    const wrapper = mountAudio({ dataUrl: 'http://localhost/audio.ogg' });
    try {
      const time = wrapper.get('.tabular-nums');
      const audio = wrapper.get('audio');
      await audio.trigger('loadedmetadata');
      expect(time.text()).toBe('0:10');

      audio.element.currentTime = 3;
      await audio.trigger('timeupdate');

      expect(time.text()).toBe('0:03 / 0:10');
    } finally {
      wrapper.unmount();
      duration.mockRestore();
    }
  });

  it('allows setting playback speed before playing compact audio without a mute control', async () => {
    const wrapper = mountAudio(
      { dataUrl: 'http://localhost/audio.ogg' },
      { compactControls: true }
    );
    const audio = wrapper.get('audio');
    const speed = wrapper.get('button[aria-label^="Change playback speed"]');

    expect(wrapper.find('button[aria-label="Mute audio"]').exists()).toBe(
      false
    );
    expect(speed.text()).toBe('1x');
    await speed.trigger('click');
    expect(audio.element.playbackRate).toBe(1.5);
    expect(speed.text()).toBe('1.5x');
    wrapper.unmount();
  });

  it.each([
    [
      { available: false, reason: 'quota_exhausted' },
      'No internal actions left this month',
    ],
    [
      { available: false, reason: 'plan_unavailable' },
      'Available on higher plans',
    ],
  ])('disables the button with a specific quota reason', (quota, tooltip) => {
    const wrapper = mountAudio({
      id: 8,
      dataUrl: 'http://localhost/audio.ogg',
      transcriptionQuota: quota,
    });
    const button = wrapper.get(`button[aria-label="${tooltip}"]`);

    expect(button.attributes('disabled')).toBeDefined();
    expect(button.attributes('aria-label')).toBe(tooltip);
  });

  it('hides the transcription button when the account administrator disabled it', () => {
    const wrapper = mountAudio({
      id: 8,
      dataUrl: 'http://localhost/audio.ogg',
      transcriptionQuota: { available: false, reason: 'account_disabled' },
    });

    expect(wrapper.find('button[aria-label="Transcribe audio"]').exists()).toBe(
      false
    );
  });

  it('shows a spinning loader in the player row while transcription is pending', async () => {
    let finishTranscription;
    ConversationAPI.transcribeAudio.mockReturnValue(
      new Promise(resolve => {
        finishTranscription = resolve;
      })
    );
    const wrapper = mountAudio({
      id: 8,
      dataUrl: 'http://localhost/audio.ogg',
      transcriptionQuota: { available: true, units: 1 },
    });
    const button = wrapper.get('button[aria-label="Transcribe audio"]');

    await button.trigger('click');

    expect(button.attributes('disabled')).toBeDefined();
    expect(button.element.closest('[data-audio-tools]').parentElement).toBe(
      wrapper.get('audio + div > div').element
    );
    expect(button.html()).toContain('i-lucide-loader-circle');
    expect(button.find('icon-stub').classes()).toContain('animate-spin');

    finishTranscription({ data: { transcriptions: '' } });
    await flushPromises();
  });

  it('replaces the button with the transcript after a successful request', async () => {
    ConversationAPI.transcribeAudio.mockResolvedValue({
      data: { success: true, transcriptions: 'Recognized words' },
    });
    const wrapper = mountAudio({
      id: 8,
      dataUrl: 'http://localhost/audio.ogg',
      transcriptionQuota: { available: true, units: 1 },
    });

    await wrapper.get('button[aria-label="Transcribe audio"]').trigger('click');

    expect(ConversationAPI.transcribeAudio).toHaveBeenCalledWith({
      conversationId: 42,
      attachmentId: 8,
    });
    expect(wrapper.text()).toContain('Recognized words');
    expect(wrapper.find('button[aria-label="Transcribe audio"]').exists()).toBe(
      false
    );
    expect(wrapper.get('.p-3.rounded-lg.break-words').text()).toBe(
      'Recognized words'
    );
    expect(wrapper.find('.i-woot-copilot').exists()).toBe(false);
  });
});

describe('Background audio work', () => {
  const attachment = {
    id: 8,
    dataUrl: 'http://localhost/audio.ogg',
    transcriptionQuota: { available: true, units: 6 },
    audioReviewQuota: { available: true, eligible: true, units: 2 },
  };
  const teamAudio = { ...attachment, audioReviewQuota: { eligible: false } };
  const accepted = { data: { status: 'processing', request_id: 'r1' } };
  const update = (wrapper, changes) =>
    wrapper.setData({
      attachment: { ...wrapper.vm.attachment, ...changes },
    });

  beforeEach(() => {
    vi.clearAllMocks();
    chat.current = {};
  });

  it('keeps showing the transcription in progress until the updated message brings the text', async () => {
    ConversationAPI.transcribeAudio.mockResolvedValue(accepted);
    const wrapper = mountAudio(teamAudio);
    const button = wrapper.get('button[aria-label="Transcribe audio"]');
    await button.trigger('click');
    await flushPromises();

    expect(wrapper.get('[role="status"]').text()).toBe('Transcribing audio…');
    expect(button.attributes('disabled')).toBeDefined();
    await button.trigger('click');
    expect(ConversationAPI.transcribeAudio).toHaveBeenCalledOnce();

    await update(wrapper, { transcribedText: 'Recognized words' });
    expect(wrapper.text()).toContain('Recognized words');
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
  });

  it('shows work in progress after reloading or when another agent started it', () => {
    const wrapper = mountAudio({
      ...attachment,
      audioWork: { review: { id: 'other', status: 'processing' } },
    });
    expect(wrapper.get('[role="status"]').text()).toBe('Copilot is listening…');
    wrapper
      .findAll('[data-audio-tools] button')
      .forEach(button => expect(button.attributes('disabled')).toBeDefined());
  });

  it('tells only the agent who asked when the work fails and lets them retry', async () => {
    ConversationAPI.reviewAudio.mockResolvedValue(accepted);
    const failed = { review: { id: 'r1', status: 'failed' } };
    const other = mountAudio({ ...attachment, audioWork: failed });
    const wrapper = mountAudio(attachment);
    await wrapper
      .get('button[aria-label="Summarize with Copilot"]')
      .trigger('click');
    await flushPromises();
    await update(wrapper, { audioWork: failed });
    await flushPromises();

    expect(other.find('[role="alert"]').exists()).toBe(false);
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
    expect(wrapper.get('[role="alert"]').text()).toContain(
      'Could not summarize the audio.'
    );
    await wrapper.get('[role="alert"] button').trigger('click');
    expect(ConversationAPI.reviewAudio).toHaveBeenCalledTimes(2);
  });

  it.each([{}, { review: { id: 'r2', status: 'failed' } }])(
    'accepts the server replacing its local work with %j',
    async audioWork => {
      ConversationAPI.reviewAudio.mockResolvedValue(accepted);
      const wrapper = mountAudio(attachment);
      await wrapper
        .get('button[aria-label="Summarize with Copilot"]')
        .trigger('click');
      await flushPromises();

      await update(wrapper, { audioWork });
      await flushPromises();

      expect(wrapper.find('[role="status"]').exists()).toBe(false);
      expect(wrapper.get('[role="alert"]').text()).toContain(
        'Could not summarize the audio.'
      );
      expect(
        wrapper
          .get('button[aria-label="Summarize with Copilot"]')
          .attributes('disabled')
      ).toBeUndefined();
      wrapper.unmount();
    }
  );

  it.each(['review', 'transcription'])(
    'expires a local %s without a server update',
    async kind => {
      vi.useFakeTimers();
      ConversationAPI.reviewAudio.mockResolvedValue(accepted);
      ConversationAPI.transcribeAudio.mockResolvedValue(accepted);
      const wrapper = mountAudio(kind === 'review' ? attachment : teamAudio);
      const label =
        kind === 'review' ? 'Summarize with Copilot' : 'Transcribe audio';
      try {
        await wrapper.get(`button[aria-label="${label}"]`).trigger('click');
        await flushPromises();
        await vi.advanceTimersByTimeAsync(15 * 60 * 1000 - 1000);
        expect(wrapper.find('[role="status"]').exists()).toBe(true);
        await vi.advanceTimersByTimeAsync(1000);
        expect(wrapper.find('[role="status"]').exists()).toBe(false);
        expect(
          wrapper.get(`button[aria-label="${label}"]`).attributes('disabled')
        ).toBeUndefined();
        if (kind === 'review') {
          await wrapper.get('[role="alert"] button').trigger('click');
          expect(ConversationAPI.reviewAudio).toHaveBeenCalledTimes(2);
        } else {
          expect(useAlert).toHaveBeenCalledWith(
            messages.AUDIO_TRANSCRIPTION.ERROR
          );
        }
      } finally {
        wrapper.unmount();
        vi.useRealTimers();
      }
    }
  );

  it('follows another request through processing and failure', async () => {
    ConversationAPI.reviewAudio.mockResolvedValue(accepted);
    const wrapper = mountAudio(attachment);
    await wrapper
      .get('button[aria-label="Summarize with Copilot"]')
      .trigger('click');
    await flushPromises();
    await update(wrapper, {
      audioWork: {
        review: {
          id: 'r2',
          status: 'processing',
          startedAt: Date.now() / 1000,
        },
      },
    });
    expect(wrapper.find('[role="status"]').exists()).toBe(true);
    await update(wrapper, {
      audioWork: { review: { id: 'r2', status: 'failed' } },
    });
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    wrapper.unmount();
  });

  it('ignores a late acceptance after the server has replaced the request', async () => {
    let accept;
    ConversationAPI.reviewAudio.mockReturnValueOnce(
      new Promise(resolve => {
        accept = resolve;
      })
    );
    const wrapper = mountAudio(attachment);
    await wrapper
      .get('button[aria-label="Summarize with Copilot"]')
      .trigger('click');
    await update(wrapper, {
      audioWork: { review: { id: 'r2', status: 'failed' } },
    });
    accept(accepted);
    await flushPromises();
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    wrapper.unmount();
  });

  it('uses the original server deadline after mounting and releases its timer on unmount', async () => {
    vi.useFakeTimers();
    const wrapper = mountAudio({
      ...attachment,
      audioWork: {
        review: {
          id: 'r1',
          status: 'processing',
          startedAt: Date.now() / 1000 - 14 * 60,
        },
      },
    });
    try {
      await vi.advanceTimersByTimeAsync(60 * 1000);
      expect(wrapper.find('[role="status"]').exists()).toBe(false);
      expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    } finally {
      wrapper.unmount();
      expect(vi.getTimerCount()).toBe(0);
      vi.useRealTimers();
    }
  });

  it('notices a failure that arrived before the answer to the request', async () => {
    ConversationAPI.transcribeAudio.mockResolvedValue(accepted);
    const wrapper = mountAudio({
      ...teamAudio,
      audioWork: {
        transcription: {
          id: 'r1',
          status: 'failed',
          quota: { reason: 'quota_exhausted' },
        },
      },
    });
    await wrapper.get('button[aria-label="Transcribe audio"]').trigger('click');
    await flushPromises();

    expect(useAlert).toHaveBeenCalledWith(
      'No internal actions left this month'
    );
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
  });
});

describe('Audio review', () => {
  const attachment = {
    id: 8,
    dataUrl: 'http://localhost/audio.ogg',
    transcriptionQuota: { available: true, units: 6 },
    audioReviewQuota: { available: true, eligible: true, units: 2 },
  };
  const review = {
    locale: 'en',
    lines: [
      { kind: 'request', text: 'Ten bags of cement and two shovels' },
      { kind: 'purpose', text: 'Friday at the building site' },
      { kind: 'missing', text: 'Delivery address' },
    ],
  };

  beforeEach(() => {
    vi.clearAllMocks();
    chat.current = {};
  });

  it('offers Copilot as the only action, without a separate transcription', () => {
    const wrapper = mountAudio(attachment);
    const button = wrapper.get('button[aria-label="Summarize with Copilot"]');
    expect(button.text()).toBe('');
    expect(wrapper.findAll('[data-audio-tools] button')).toHaveLength(1);
    expect(button.attributes('title')).toBeUndefined();
    expect(button.attributes('disabled')).toBeUndefined();
  });

  it.each([
    [{ reason: 'plan_unavailable' }, 'Available on higher plans'],
    [{ reason: 'quota_exhausted' }, 'No internal actions left this month'],
    [
      { reason: 'quota_insufficient', units: 2, remaining: 1 },
      'This audio costs 2 internal actions; 1 remaining',
    ],
  ])('disables Copilot and explains why: %j', async (quota, tooltip) => {
    const wrapper = mountAudio({
      ...attachment,
      audioReviewQuota: { eligible: true, available: false, ...quota },
    });
    const button = wrapper.get(`button[aria-label="${tooltip}"]`);
    expect(button.attributes('disabled')).toBeDefined();
    expect(wrapper.findAll('[data-audio-tools] button')).toHaveLength(1);
  });

  it('shows no audio help when the account turned transcription off', () => {
    const wrapper = mountAudio({
      ...attachment,
      transcriptionQuota: { available: false, reason: 'account_disabled' },
      audioReviewQuota: {
        eligible: true,
        available: false,
        reason: 'account_disabled',
      },
    });
    expect(wrapper.find('[data-audio-tools]').exists()).toBe(false);
  });

  it('keeps the listening state until the summary arrives, even once the text is ready', async () => {
    ConversationAPI.reviewAudio.mockResolvedValue({
      data: { status: 'processing', request_id: 'r1' },
    });
    const wrapper = mountAudio(attachment);
    const button = wrapper.get('button[aria-label="Summarize with Copilot"]');
    expect(button.find('.copilot-listening').exists()).toBe(false);
    await button.trigger('click');
    await flushPromises();
    // The face listens in the panel; the button keeps its place, unseen.
    expect(button.find('.copilot-listening').exists()).toBe(false);
    expect(button.classes()).toContain('!opacity-0');
    const face = wrapper.get('section .copilot-listening').element;
    expect(face.classList).toContain('size-11');

    await wrapper.setData({
      attachment: { ...attachment, transcribedText: 'Customer speech' },
    });
    expect(wrapper.find('.copilot-listening').exists()).toBe(true);
    expect(wrapper.text()).not.toContain('Customer speech');

    await wrapper.setData({
      attachment: {
        ...attachment,
        transcribedText: 'Customer speech',
        audioReview: review,
      },
    });
    expect(wrapper.find('.copilot-listening').exists()).toBe(false);
    expect(wrapper.get('section svg').element).toBe(face);
    expect(face.classList).toContain('size-4');
    expect(wrapper.find('.review-arrival dl').exists()).toBe(true);
    expect(
      mountAudio({ ...attachment, audioReview: review })
        .find('.review-arrival')
        .exists()
    ).toBe(false);
  });

  describe('face movement', () => {
    const working = {
      ...attachment,
      audioWork: { review: { id: 'r1', status: 'processing' } },
    };
    const done = { ...attachment, audioReview: review };
    let animate;

    beforeEach(() => {
      animate = vi.fn();
      Element.prototype.animate = animate;
      vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(
        function rect() {
          return this.classList.contains('size-11')
            ? { left: 100, top: 30, width: 44 }
            : { left: 10, top: 10, width: 16 };
        }
      );
    });
    afterEach(() => {
      delete Element.prototype.animate;
      vi.restoreAllMocks();
      vi.unstubAllGlobals();
    });

    it('shrinks the listening face into the summary heading', async () => {
      const wrapper = mountAudio(working);
      await wrapper.setData({ attachment: done });
      await flushPromises();
      expect(animate).toHaveBeenCalledOnce();
      expect(animate.mock.calls[0][0][0].transform).toBe(
        'translate(90px, 20px) scale(2.75)'
      );
    });

    it('does not move for a saved summary or after a failure', async () => {
      mountAudio(done);
      const wrapper = mountAudio(working);
      await wrapper.setData({
        attachment: {
          ...attachment,
          audioWork: { review: { id: 'r1', status: 'failed' } },
        },
      });
      await flushPromises();
      expect(animate).not.toHaveBeenCalled();
      expect(wrapper.find('.copilot-listening').exists()).toBe(false);
      expect(wrapper.find('[role="alert"]').exists()).toBe(true);
    });

    it('does not move when the agent prefers reduced motion', async () => {
      vi.stubGlobal('matchMedia', query => ({
        matches: query.includes('reduce'),
        addEventListener: () => {},
        removeEventListener: () => {},
      }));
      const wrapper = mountAudio(working);
      await wrapper.setData({ attachment: done });
      await flushPromises();
      expect(animate).not.toHaveBeenCalled();
      expect(wrapper.find('dl').exists()).toBe(true);
    });
  });

  it('hides the action for an ineligible recording', () => {
    const wrapper = mountAudio({
      ...attachment,
      audioReviewQuota: { eligible: false },
    });
    expect(
      wrapper.find('button[aria-label="Summarize with Copilot"]').exists()
    ).toBe(false);
  });

  it.each([
    { status: 'pending', captain_state: 'ai' },
    { status: 'pending', bot_handling: true },
  ])(
    'hides the action while the persisted conversation belongs to AI: %j',
    selected => {
      chat.current = selected;
      const wrapper = mountAudio(attachment);
      expect(
        wrapper.find('button[aria-label="Summarize with Copilot"]').exists()
      ).toBe(false);
      expect(
        wrapper.find('button[aria-label="Transcribe audio"]').exists()
      ).toBe(true);
    }
  );

  it('sends one request for two rapid clicks and shows the pending state', async () => {
    let finish;
    ConversationAPI.reviewAudio.mockReturnValue(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    const wrapper = mountAudio(attachment);
    const button = wrapper.get('button[aria-label="Summarize with Copilot"]');
    await button.trigger('click');
    await button.trigger('click');
    expect(ConversationAPI.reviewAudio).toHaveBeenCalledExactlyOnceWith({
      conversationId: 42,
      attachmentId: 8,
    });
    expect(button.attributes('aria-busy')).toBe('true');
    expect(wrapper.get('[role="status"]').text()).toBe('Copilot is listening…');
    finish({ data: { review, transcriptions: 'Original customer speech.' } });
    await flushPromises();
    expect(wrapper.text()).toContain('Ten bags of cement');
    expect(wrapper.text()).toContain('Missing');
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
  });

  it('keeps a saved summary visible with zero remaining quota and toggles full text without a request', async () => {
    const wrapper = mountAudio({
      ...attachment,
      audioReview: review,
      transcribedText: 'Original customer speech.'.repeat(20),
      audioReviewQuota: {
        eligible: true,
        available: false,
        reason: 'quota_exhausted',
      },
    });
    expect(
      wrapper.find('button[aria-label="Summarize with Copilot"]').exists()
    ).toBe(false);
    const fullText = wrapper
      .findAll('button')
      .find(item => item.text() === 'Show text');
    await fullText.trigger('click');
    expect(wrapper.text()).toContain('Original customer speech.'.repeat(20));
    expect(wrapper.find('dl').exists()).toBe(false);
    await wrapper
      .findAll('button')
      .find(item => item.text() === 'Show summary')
      .trigger('click');
    expect(wrapper.find('dl').exists()).toBe(true);
    expect(ConversationAPI.reviewAudio).not.toHaveBeenCalled();
    expect(ConversationAPI.transcribeAudio).not.toHaveBeenCalled();
  });

  it('shows a retry after a provider failure', async () => {
    ConversationAPI.reviewAudio.mockRejectedValueOnce(new Error('timeout'));
    const wrapper = mountAudio(attachment);
    await wrapper
      .get('button[aria-label="Summarize with Copilot"]')
      .trigger('click');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toContain(
      'Could not summarize the audio.'
    );
    ConversationAPI.reviewAudio.mockResolvedValueOnce({
      data: { review, transcriptions: 'Speech' },
    });
    await wrapper.get('[role="alert"] button').trigger('click');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').exists()).toBe(false);
    expect(wrapper.find('dl').exists()).toBe(true);
  });

  it('reuses the internal-quota notice on a quota race', async () => {
    ConversationAPI.reviewAudio.mockRejectedValueOnce({
      response: {
        data: { quota: { reason: 'quota_exhausted', units: 2, remaining: 0 } },
      },
    });
    const wrapper = mountAudio(attachment);
    await wrapper
      .get('button[aria-label="Summarize with Copilot"]')
      .trigger('click');
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith(
      'No internal actions left this month'
    );
    expect(
      wrapper
        .get('button[aria-label="No internal actions left this month"]')
        .attributes('disabled')
    ).toBeDefined();
  });

  it('renders AI output as text without HTML execution or an action', () => {
    const wrapper = mountAudio({
      ...attachment,
      audioReview: {
        lines: [
          { kind: 'summary', text: '<img src=x onerror="sendMessage()">' },
        ],
      },
      transcribedText: 'Customer speech',
    });
    expect(wrapper.get('dl').text()).toContain('<img src=x');
    expect(wrapper.get('dl').find('img').exists()).toBe(false);
    expect(wrapper.findAll('dt')).toHaveLength(0);
    expect(ConversationAPI.reviewAudio).not.toHaveBeenCalled();
  });

  it.each([
    ['en', 'Summarize with Copilot', 'Asks', 'For', 'Missing'],
    ['es', 'Resumir con Copilot', 'Pide', 'Para', 'Falta'],
  ])(
    'uses the %s interface language',
    (locale, label, asks, purpose, missing) => {
      const wrapper = mountAudio(
        { ...attachment, audioReview: review, transcribedText: 'Speech' },
        { locale }
      );
      expect(
        mountAudio(attachment, { locale })
          .find(`button[aria-label="${label}"]`)
          .exists()
      ).toBe(true);
      expect(wrapper.findAll('dt').map(item => item.text())).toEqual([
        asks,
        purpose,
        missing,
      ]);
    }
  );

  it('gives only the text of a short audio, with a single Copilot action', async () => {
    ConversationAPI.transcribeAudio.mockResolvedValue({
      data: { status: 'processing', request_id: 'r1' },
    });
    const short = { ...attachment, duration: 60 };
    const wrapper = mountAudio(short);
    expect(wrapper.findAll('[data-audio-tools] button')).toHaveLength(1);
    const button = wrapper.get('button[aria-label="Transcribe with Copilot"]');
    await button.trigger('click');
    await flushPromises();
    expect(ConversationAPI.reviewAudio).not.toHaveBeenCalled();
    expect(button.find('.copilot-listening').exists()).toBe(true);
    expect(wrapper.get('[role="status"]').text()).toBe('Copilot is listening…');

    await wrapper.setData({
      attachment: { ...short, transcribedText: 'Short speech' },
    });
    expect(wrapper.text()).toContain('Short speech');
    expect(wrapper.find('[data-audio-tools]').exists()).toBe(false);
  });

  it('still offers the included summary of a long audio that already has its text', () => {
    const wrapper = mountAudio({
      ...attachment,
      duration: 61,
      transcribedText: 'Long speech',
      audioReviewQuota: { available: true, eligible: true, units: 0 },
    });
    expect(
      wrapper.find('button[aria-label="Summarize with Copilot"]').exists()
    ).toBe(true);
    expect(wrapper.findAll('[data-audio-tools] button')).toHaveLength(1);
  });
});
