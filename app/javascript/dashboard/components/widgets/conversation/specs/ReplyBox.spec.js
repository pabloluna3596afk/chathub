import { shallowMount, flushPromises } from '@vue/test-utils';
import { useCaptain } from 'dashboard/composables/useCaptain';
import { REPLY_EDITOR_MODES } from 'dashboard/components/widgets/WootWriter/constants';
import { nextTick } from 'vue';
import { createStore } from 'vuex';
import ReplyBox from '../ReplyBox.vue';
import WhatsappTemplates from '../WhatsappTemplates/Modal.vue';
import SendCenter from 'dashboard/components-next/whatsapp/send-center/SendCenter.vue';

it('keeps WhatsApp composer files separate with the caption only on the first', () => {
  const context = {
    attachedFiles: [{ blobSignedId: 'first' }, { blobSignedId: 'second' }],
    currentChat: { id: 11 },
    sender: { id: 1 },
    isAnInstagramChannel: false,
    isATiktokChannel: false,
    setReplyToInPayload: payload => payload,
  };

  const payloads = ReplyBox.methods.getMultipleMessagesPayload.call(
    context,
    'Caption'
  );

  expect(payloads.map(payload => payload.files)).toEqual([
    ['first'],
    ['second'],
  ]);
  expect(payloads.map(payload => payload.message)).toEqual(['Caption', '']);
});

describe('saved response attachments', () => {
  it('keeps the destination and avoids attaching the same saved file twice', () => {
    const context = {
      attachmentChannel: { channelType: 'Channel::WebWidget' },
      currentChat: { id: 11 },
      isPrivate: false,
      attachedFiles: [],
      $emit: vi.fn(),
    };
    const response = {
      content: 'Shipping guide',
      files: [
        {
          signed_id: 'saved-file',
          filename: 'guide.pdf',
          content_type: 'application/pdf',
          byte_size: 1024,
          file_url: '/guide.pdf',
        },
      ],
    };
    ReplyBox.methods.attachCannedFiles.call(context, response);
    ReplyBox.methods.attachCannedFiles.call(context, response);
    expect(context.attachedFiles).toHaveLength(1);
    expect(context.attachedFiles[0]).toMatchObject({
      currentChatId: 11,
      blobSignedId: 'saved-file',
    });
    expect(context.$emit).toHaveBeenCalledTimes(1);
  });

  it('sends saved files by signed ID when direct uploads are disabled', () => {
    const context = {
      globalConfig: { directUploadsEnabled: false },
      currentChat: { id: 11 },
      attachedFiles: [{ blobSignedId: 'saved-file', resource: {} }],
      getMessageWithQuotedEmailText: message => message,
      setReplyToInPayload: payload => payload,
      isPrivate: true,
    };
    const payload = ReplyBox.methods.getMessagePayload.call(context, 'Guide');
    expect(payload.files).toEqual(['saved-file']);
    expect(payload.private).toBe(true);
  });
});

describe('attachment destination while reading a file', () => {
  it('announces a completed attachment so the panel can reveal its composer', () => {
    const reader = {
      readAsDataURL: vi.fn(),
      result: 'data:image/png;base64,test',
    };
    const fileReader = vi
      .spyOn(window, 'FileReader')
      .mockImplementation(function createReader() {
        return reader;
      });
    const context = {
      showFileUpload: true,
      accountId: 1,
      currentChat: { id: 11 },
      attachedFiles: [],
      $emit: vi.fn(),
    };
    ReplyBox.methods.attachFile.call(context, {
      file: { file: new File(['image'], 'photo.png', { type: 'image/png' }) },
    });
    reader.onloadend();
    expect(context.attachedFiles[0].currentChatId).toBe(11);
    expect(context.$emit).toHaveBeenCalledWith('attachmentAdded');
    fileReader.mockRestore();
  });
  it('discards a file whose preview finishes after changing conversations', () => {
    const reader = {
      readAsDataURL: vi.fn(),
      result: 'data:image/png;base64,test',
    };
    const fileReader = vi
      .spyOn(window, 'FileReader')
      .mockImplementation(function createReader() {
        return reader;
      });
    const context = {
      showFileUpload: true,
      accountId: 1,
      currentChat: { id: 11 },
      attachedFiles: [],
    };
    ReplyBox.methods.attachFile.call(context, {
      file: { file: new File(['image'], 'photo.png', { type: 'image/png' }) },
    });
    context.currentChat = { id: 12 };
    reader.onloadend();
    expect(context.attachedFiles).toEqual([]);
    fileReader.mockRestore();
  });
});

vi.mock('dashboard/composables/useCaptain');
import { prefetchCatalog } from 'dashboard/helper/whatsappCatalogCache';

vi.mock('dashboard/helper/whatsappCatalogCache', () => ({
  prefetchCatalog: vi.fn(),
}));

const CHANNELS = [
  { name: 'WhatsApp Cloud', inbox: { channel_type: 'Channel::Whatsapp' } },
  {
    name: 'Twilio WhatsApp',
    inbox: { channel_type: 'Channel::TwilioSms', medium: 'whatsapp' },
  },
  { name: 'API', inbox: { channel_type: 'Channel::Api' } },
  { name: 'Instagram', inbox: { channel_type: 'Channel::Instagram' } },
  { name: 'TikTok', inbox: { channel_type: 'Channel::Tiktok' } },
  { name: 'Facebook', inbox: { channel_type: 'Channel::FacebookPage' } },
  { name: 'Line', inbox: { channel_type: 'Channel::Line' } },
  { name: 'Telegram', inbox: { channel_type: 'Channel::Telegram' } },
  { name: 'Email', inbox: { channel_type: 'Channel::Email' } },
  { name: 'Web widget', inbox: { channel_type: 'Channel::WebWidget' } },
];

const exemptFromMessagingWindow = name =>
  ['WhatsApp Cloud', 'Twilio WhatsApp', 'API'].includes(name);

const REPLIABLE = {
  id: 1,
  inbox_id: 1,
  can_reply: true,
  status: 'open',
  meta: { sender: { id: 2 } },
  messages: [],
};

const buildStore = ({
  inbox,
  chat,
  templates,
  drafts = {},
  uiSettings = {},
  inboxes,
  lastEmail = null,
  isMetaMessageSendingDisabled = false,
  catalogEnabled = true,
}) =>
  createStore({
    state: {
      chat: { ...REPLIABLE, ...chat },
      replyEditorMode: REPLY_EDITOR_MODES.REPLY,
      drafts: { ...drafts },
    },
    mutations: {
      selectChat: (s, c) => {
        s.chat = c;
      },
      setReplyEditorMode: (s, mode) => {
        s.replyEditorMode = mode;
      },
      setDraft: (s, { key, message }) => {
        s.drafts = { ...s.drafts, [key]: message };
      },
    },
    actions: {
      'draftMessages/setReplyEditorMode': ({ commit }, { mode }) =>
        commit('setReplyEditorMode', mode),
      'draftMessages/set': ({ commit }, payload) => commit('setDraft', payload),
    },
    getters: {
      getSelectedChat: s => s.chat,
      getCurrentUser: () => ({ id: 7, name: 'Agent', accounts: [] }),
      getCurrentAccountId: () => 1,
      getMessageSignature: () => '',
      getUISettings: () => uiSettings,
      getLastEmailInSelectedChat: () => lastEmail,
      'globalConfig/get': () => ({}),
      'globalConfig/isMetaMessageSendingDisabled': () =>
        isMetaMessageSendingDisabled,
      'inboxes/getInbox': () => inboxId => ({
        id: inboxId,
        ...(inboxes?.[inboxId] || inbox),
      }),
      'inboxes/getWhatsAppTemplates': () => () => templates,
      'contacts/getContact': () => () => ({}),
      'draftMessages/get': s => key => s.drafts[key] || '',
      'draftMessages/getReplyEditorMode': s => s.replyEditorMode,
      'accounts/isFeatureEnabledonAccount': () => (_, flag) =>
        flag === 'whatsapp_catalog' && catalogEnabled,
      'accounts/getAccount': () => () => ({}),
      'portals/allPortals': () => [],
      'integrations/getUIFlags': () => ({ isFetching: false }),
    },
  });

const mountWith = ({
  inbox,
  chat,
  templates = [{ name: 'greeting' }],
  drafts,
  uiSettings,
  inboxes,
  lastEmail,
  isMetaMessageSendingDisabled,
  catalogEnabled,
}) => {
  const store = buildStore({
    inbox,
    chat,
    templates,
    drafts,
    uiSettings,
    inboxes,
    lastEmail,
    isMetaMessageSendingDisabled,
    catalogEnabled,
  });
  const wrapper = shallowMount(ReplyBox, {
    global: {
      plugins: [store],
      mocks: { $t: key => key },
      // Exercise real transitions in the editor instead of stubbing their lifecycle.
      stubs: { transition: false },
    },
  });
  return { wrapper, store };
};

const topPanel = wrapper =>
  wrapper.findComponent({ name: 'ReplyTopPanel' }).props();
const bottomPanel = wrapper =>
  wrapper.findComponent({ name: 'ReplyBottomPanel' }).props();
const editor = wrapper =>
  wrapper.findComponent({ name: 'WootMessageEditor' }).props();

describe('ReplyBox', () => {
  beforeEach(() => {
    useCaptain.mockReturnValue({
      processEvent: vi.fn().mockResolvedValue({ message: 'Suggested reply' }),
      followUp: vi.fn(),
      currentChat: { value: { id: 1 } },
    });
  });

  it.each(['toggleCannedMenu', 'toggleMacrosMenu'])(
    'hides the bottom row only on mobile during %s and restores it on close',
    async method => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
      });
      const panel = wrapper.getComponent({ name: 'ReplyBottomPanel' });
      const input = wrapper.getComponent({ name: 'WootMessageEditor' });
      input.vm.closeComposerPickers = vi.fn();
      input.vm.focusEditorInputField = vi.fn();
      expect(panel.props('hideOnMobile')).toBe(false);
      wrapper.vm[method](true);
      await nextTick();
      expect(panel.props('hideOnMobile')).toBe(true);
      wrapper.vm[method](false);
      await nextTick();
      expect(panel.props('hideOnMobile')).toBe(false);
      wrapper.vm.openCannedResponsesModal();
      await nextTick();
      expect(panel.props('hideOnMobile')).toBe(true);
      wrapper.vm.hideCannedResponsesModal();
      await nextTick();
      expect(panel.props('hideOnMobile')).toBe(false);
      wrapper.unmount();
    }
  );

  it('closes pickers before sending and restores focus after dismissing canned responses', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    const input = wrapper.getComponent({ name: 'WootMessageEditor' });
    input.vm.closeComposerPickers = vi.fn();
    input.vm.focusEditorInputField = vi.fn();
    const proceed = vi
      .spyOn(wrapper.vm, 'proceedAfterAssignmentCheck')
      .mockResolvedValue();
    wrapper.vm.openCannedResponsesModal();
    expect(input.vm.closeComposerPickers).toHaveBeenCalledOnce();
    expect(wrapper.vm.showCannedResponsesModal).toBe(true);
    wrapper.vm.hideCannedResponsesModal();
    expect(input.vm.focusEditorInputField).toHaveBeenCalledWith(null);
    wrapper.vm.openCannedResponsesModal();
    await wrapper.vm.onSendReply();
    expect(input.vm.closeComposerPickers).toHaveBeenCalledTimes(3);
    expect(wrapper.vm.showCannedResponsesModal).toBe(false);
    expect(proceed).toHaveBeenCalledOnce();
    wrapper.unmount();
  });

  it.each([REPLY_EDITOR_MODES.NOTE, REPLY_EDITOR_MODES.REPLY])(
    'renders an intact return symbol in %s mode',
    async mode => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        uiSettings: { editor_message_key: 'enter' },
      });
      await wrapper.vm.setReplyMode(mode);
      expect(wrapper.vm.replyButtonLabel).toBe(
        `${mode === REPLY_EDITOR_MODES.NOTE ? 'CONVERSATION.REPLYBOX.CREATE' : 'CONVERSATION.REPLYBOX.SEND'} (↵)`
      );
      wrapper.unmount();
    }
  );

  it.each([false, true])(
    'joins the quote to the editor when private=%s',
    async isPrivate => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Whatsapp' },
        chat: { can_reply: false },
      });
      if (isPrivate) await wrapper.vm.setReplyMode(REPLY_EDITOR_MODES.NOTE);
      await wrapper.setData({
        inReplyTo: { id: 8, content: 'Long quoted text '.repeat(100) },
      });
      const quote = wrapper.getComponent({ name: 'ReplyToMessage' });
      const input = wrapper.getComponent({ name: 'WootMessageEditor' });
      expect(quote.classes().includes('!bg-n-amber-12/5')).toBe(isPrivate);
      expect(quote.element.nextElementSibling).toBe(input.element);
      expect(input.classes()).toContain('!rounded-t-none');
      expect(input.props('disabled')).toBe(!isPrivate);
      await wrapper.vm.copilot.execute('reply_suggestion', '');
      await nextTick();
      expect(wrapper.findComponent({ name: 'ReplyToMessage' }).exists()).toBe(
        false
      );
      wrapper.unmount();
    }
  );

  it.each([REPLY_EDITOR_MODES.NOTE, REPLY_EDITOR_MODES.REPLY])(
    'exits Copilot when switching to %s and preserves the draft',
    async mode => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
      });
      await wrapper.vm.setReplyMode(
        mode === REPLY_EDITOR_MODES.NOTE
          ? REPLY_EDITOR_MODES.REPLY
          : REPLY_EDITOR_MODES.NOTE
      );
      await wrapper.setData({ message: 'Original draft' });
      const draftKey = wrapper.vm.editorStateId;
      await wrapper.vm.copilot.execute('reply_suggestion', '');
      await nextTick();
      expect(
        wrapper.findComponent({ name: 'CopilotReplyBottomPanel' }).exists()
      ).toBe(true);
      wrapper
        .findComponent({ name: 'ReplyTopPanel' })
        .vm.$emit('setReplyMode', mode);
      await nextTick();
      expect(
        wrapper.findComponent({ name: 'CopilotReplyBottomPanel' }).exists()
      ).toBe(false);
      expect(wrapper.findComponent({ name: 'ReplyBottomPanel' }).exists()).toBe(
        true
      );
      expect(wrapper.vm.copilot.generatedContent.value).toBe('');
      expect(wrapper.vm.$store.state.drafts[draftKey]).toBe('Original draft');
      wrapper.unmount();
    }
  );

  it('dismisses the reply quote on Escape only when no other layer is open', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::Whatsapp' },
      chat: { can_reply: false },
    });
    await wrapper.vm.setReplyMode(REPLY_EDITOR_MODES.NOTE);
    await wrapper.setData({
      inReplyTo: { id: 8, content: 'Quoted text' },
      showCannedMenu: true,
    });
    const pressEscape = () =>
      document.dispatchEvent(
        new KeyboardEvent('keydown', {
          key: 'Escape',
          code: 'Escape',
          bubbles: true,
        })
      );
    pressEscape();
    await nextTick();
    expect(wrapper.findComponent({ name: 'ReplyToMessage' }).exists()).toBe(
      true
    );
    await wrapper.setData({ showCannedMenu: false });
    pressEscape();
    await nextTick();
    expect(wrapper.findComponent({ name: 'ReplyToMessage' }).exists()).toBe(
      false
    );
    wrapper.unmount();
  });

  it('keeps a finished suggestion on Escape while an input is focused', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    await flushPromises();
    await wrapper.vm.copilot.execute('reply_suggestion', '');
    const input = document.createElement('input');
    document.body.appendChild(input);
    input.focus();
    input.dispatchEvent(
      new KeyboardEvent('keydown', {
        key: 'Escape',
        code: 'Escape',
        bubbles: true,
      })
    );
    await nextTick();
    expect(wrapper.vm.copilot.isActive.value).toBe(true);
    expect(wrapper.vm.copilot.generatedContent.value).toBeTruthy();
    expect(
      wrapper.findComponent({ name: 'CopilotReplyBottomPanel' }).exists()
    ).toBe(true);
    input.remove();
    wrapper.unmount();
  });

  it('aborts generation on A â†’ B â†’ A and ignores a late result', async () => {
    let resolveRequest;
    useCaptain().processEvent.mockImplementation(
      () =>
        new Promise(resolve => {
          resolveRequest = resolve;
        })
    );
    const { wrapper, store } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    const pending = wrapper.vm.copilot.execute('reply_suggestion', '');
    const signal = useCaptain().processEvent.mock.calls[0][2].signal;
    await nextTick();
    expect(
      wrapper.findComponent({ name: 'CopilotReplyBottomPanel' }).exists()
    ).toBe(true);
    store.commit('selectChat', { ...REPLIABLE, id: 2 });
    await nextTick();
    expect(signal.aborted).toBe(true);
    expect(wrapper.findComponent({ name: 'ReplyBottomPanel' }).exists()).toBe(
      true
    );
    store.commit('selectChat', { ...REPLIABLE });
    await nextTick();
    resolveRequest({ message: 'Old conversation reply' });
    await pending;
    await nextTick();
    expect(wrapper.vm.copilot.isActive.value).toBe(false);
    expect(wrapper.vm.copilot.generatedContent.value).toBe('');
    expect(wrapper.findComponent({ name: 'ReplyBottomPanel' }).exists()).toBe(
      true
    );
    wrapper.unmount();
  });

  it('keeps Copilot on same-conversation updates and clears it on navigation', async () => {
    const { wrapper, store } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    await wrapper.vm.copilot.execute('reply_suggestion', '');
    store.commit('selectChat', { ...REPLIABLE, messages: [{ id: 5 }] });
    await nextTick();
    expect(wrapper.vm.copilot.isActive.value).toBe(true);
    store.commit('selectChat', { ...REPLIABLE, id: 2 });
    await nextTick();
    expect(wrapper.vm.copilot.isActive.value).toBe(false);
    expect(wrapper.findComponent({ name: 'ReplyBottomPanel' }).exists()).toBe(
      true
    );
    wrapper.unmount();
  });

  it.each(['mode', 'cancel', 'unmount'])(
    'aborts generation on %s and ignores the late result',
    async exit => {
      let resolveRequest;
      useCaptain().processEvent.mockImplementation(
        () =>
          new Promise(resolve => {
            resolveRequest = resolve;
          })
      );
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
      });
      const copilot = wrapper.vm.copilot;
      const pending = copilot.execute('reply_suggestion', '');
      const signal = useCaptain().processEvent.mock.calls[0][2].signal;
      await nextTick();
      if (exit === 'mode') {
        wrapper
          .findComponent({ name: 'ReplyTopPanel' })
          .vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
      } else if (exit === 'cancel') {
        wrapper
          .findComponent({ name: 'CopilotReplyBottomPanel' })
          .vm.$emit('cancel');
      } else {
        wrapper.unmount();
      }
      await nextTick();
      expect(signal.aborted).toBe(true);
      resolveRequest({ message: 'Late reply' });
      await pending;
      expect(copilot.isActive.value).toBe(false);
      expect(copilot.generatedContent.value).toBe('');
      if (exit !== 'unmount') {
        expect(
          wrapper.findComponent({ name: 'ReplyBottomPanel' }).exists()
        ).toBe(true);
        wrapper.unmount();
      }
    }
  );

  it('discards recorded audio without sending and keeps other attachments', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    const send = vi.spyOn(wrapper.vm, 'onSendReply');
    const attachment = { id: 'document', isVoiceMessage: false };
    await wrapper.setData({
      isRecordingAudio: true,
      hasRecordedAudio: true,
      recordingAudioState: 'stopped',
      recordingAudioDurationText: '00:12',
      attachedFiles: [attachment, { id: 'audio', isVoiceMessage: true }],
    });
    bottomPanel(wrapper).toggleAudioRecorder();
    await nextTick();
    expect(wrapper.vm.isRecordingAudio).toBe(false);
    expect(wrapper.vm.hasRecordedAudio).toBe(false);
    expect(wrapper.vm.recordingAudioDurationText).toBe('00:00');
    expect(wrapper.vm.recordingAudioState).toBe('');
    expect(wrapper.vm.attachedFiles).toEqual([attachment]);
    expect(send).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('uses full-bleed chrome and keeps note amber', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    const bar = wrapper.get('.reply-box');
    expect(bar.classes()).toContain('bg-n-surface-1');
    expect(bar.classes()).not.toEqual(
      expect.arrayContaining(['mx-2', 'rounded-xl'])
    );
    expect(bottomPanel(wrapper).sendButtonText).toContain(
      'CONVERSATION.REPLYBOX.SEND'
    );
    await wrapper.vm.setReplyMode(REPLY_EDITOR_MODES.NOTE);
    expect(bar.classes()).toContain('bg-n-solid-amber');
    expect(bar.classes()).not.toContain('bg-n-surface-1');
    wrapper.unmount();
  });

  it('uses touch placeholders in both modes', async () => {
    vi.stubGlobal(
      'matchMedia',
      vi.fn(query => ({
        matches: query === '(hover: none)',
        media: query,
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      }))
    );
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    expect(editor(wrapper).placeholder).toBe(
      'CONVERSATION.FOOTER.MSG_INPUT_TOUCH'
    );
    await wrapper.vm.setReplyMode(REPLY_EDITOR_MODES.NOTE);
    expect(editor(wrapper).placeholder).toBe(
      'CONVERSATION.FOOTER.PRIVATE_MSG_INPUT_TOUCH'
    );
    wrapper.unmount();
    vi.unstubAllGlobals();
  });

  it('keeps composer placeholders on one truncated line on small screens', () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::WebWidget' },
    });
    const editorComponent = wrapper.findComponent({
      name: 'WootMessageEditor',
    });

    expect(editorComponent.classes()).toEqual(
      expect.arrayContaining([
        'max-sm:[&_.empty-node::before]:max-w-full',
        'max-sm:[&_.empty-node::before]:overflow-hidden',
        'max-sm:[&_.empty-node::before]:text-ellipsis',
        'max-sm:[&_.empty-node::before]:whitespace-nowrap',
      ])
    );
    wrapper.unmount();
  });

  it('opens the shared center on Cloud with no templates and removes the loose Flow entry', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::Whatsapp', provider: 'whatsapp_cloud' },
      templates: [],
    });
    expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(true);
    wrapper
      .findComponent({ name: 'ReplyBottomPanel' })
      .vm.$emit('selectWhatsappTemplate');
    await nextTick();
    expect(wrapper.findComponent(SendCenter).props('show')).toBe(true);
    expect(wrapper.findComponent({ name: 'WhatsappFlowSend' }).exists()).toBe(
      false
    );
    expect(wrapper.findComponent(WhatsappTemplates).props('show')).toBe(false);
  });

  it('keeps the request-contact-info picker separate from the unified toolbar action', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::Whatsapp', provider: 'whatsapp_cloud' },
      templates: [],
    });
    wrapper
      .findComponent({ name: 'ReplyBottomPanel' })
      .vm.$emit('requestContactInfoTemplate');
    await nextTick();
    expect(wrapper.findComponent(SendCenter).props('show')).toBe(false);
    expect(wrapper.findComponent(WhatsappTemplates).props()).toMatchObject({
      show: true,
      requestContactInfoOnly: true,
    });
  });

  it('passes the selected conversation and reply context to the top panel', async () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::Api' },
      chat: {
        id: 45,
        messages: [{ message_type: 0, private: false }],
      },
    });

    expect(topPanel(wrapper)).toMatchObject({
      conversationId: 45,
      mode: REPLY_EDITOR_MODES.REPLY,
    });
  });
  describe('Instagram incident restriction', () => {
    it('opens in note mode and restores only the private-note draft', async () => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::Instagram' },
        isMetaMessageSendingDisabled: true,
        drafts: {
          'draft-1-REPLY': 'unsent public reply',
          'draft-1-NOTE': 'incident note',
        },
      });
      await nextTick();

      expect(topPanel(wrapper).mode).toBe(REPLY_EDITOR_MODES.NOTE);
      expect(topPanel(wrapper).isReplyRestricted).toBe(true);
      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
      expect(editor(wrapper).editorId).toBe('draft-1-NOTE');
      expect(wrapper.vm.message).toBe('incident note');
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.NOTE
      );
      expect(store.getters['draftMessages/get']('draft-1-REPLY')).toBe(
        'unsent public reply'
      );
    });

    it('preserves draft ownership when switching to a restricted conversation', async () => {
      const drafts = {
        'draft-1-REPLY': 'conversation A reply',
        'draft-1-NOTE': 'conversation A note',
        'draft-2-REPLY': 'conversation B reply',
        'draft-2-NOTE': 'conversation B note',
      };
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        inboxes: {
          1: { channel_type: 'Channel::WebWidget' },
          2: { channel_type: 'Channel::Instagram' },
        },
        drafts,
        isMetaMessageSendingDisabled: true,
      });
      await nextTick();

      store.commit('selectChat', { ...REPLIABLE, id: 2, inbox_id: 2 });
      await nextTick();

      expect(editor(wrapper)).toMatchObject({
        editorId: 'draft-2-NOTE',
        modelValue: 'conversation B note',
      });
      Object.entries(drafts).forEach(([key, message]) => {
        expect(store.getters['draftMessages/get'](key)).toBe(message);
      });
    });
  });

  describe.each(CHANNELS)('$name', ({ name, inbox }) => {
    it('locks the composer and hides template sends when a bot owns a pending conversation', () => {
      const { wrapper } = mountWith({
        inbox,
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
      });

      expect(topPanel(wrapper).isReplyRestricted).toBe(true);
      expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(false);
      expect(bottomPanel(wrapper).enableContentTemplates).toBe(false);
      // The note composer stays usable â€” this is a restriction, not a lockout.
      expect(topPanel(wrapper).isEditorDisabled).toBe(false);
    });

    it('opens directly in note mode when a bot already owns the pending conversation', () => {
      const { wrapper, store } = mountWith({
        inbox,
        chat: {
          can_reply: false,
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
      });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.NOTE
      );
      expect(topPanel(wrapper).isEditorDisabled).toBe(false);
    });

    it('opens in reply mode for every other conversation', () => {
      const { wrapper, store } = mountWith({ inbox });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(false);
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.REPLY
      );
    });

    it.each(['open', 'resolved', 'snoozed'])(
      'leaves the composer open when a bot owns a %s conversation',
      status => {
        const { wrapper } = mountWith({
          inbox,
          chat: {
            status,
            meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
          },
        });

        expect(topPanel(wrapper).isReplyRestricted).toBe(false);
        expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(true);
      }
    );

    it('leaves the composer open when a human owns a pending conversation', () => {
      const { wrapper } = mountWith({
        inbox,
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'User' },
        },
      });

      expect(topPanel(wrapper).isReplyRestricted).toBe(false);
      expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(true);
    });

    it('matches the existing messaging-window rule when no bot is involved', () => {
      const { wrapper } = mountWith({
        inbox,
        chat: { can_reply: false, status: 'resolved' },
      });

      const stillRepliable = exemptFromMessagingWindow(name);
      expect(topPanel(wrapper).isReplyRestricted).toBe(!stillRepliable);
      expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(stillRepliable);
      // WhatsApp/API disable the editor and steer to templates; everywhere
      // else the composer falls back to a usable private note.
      expect(topPanel(wrapper).isEditorDisabled).toBe(stillRepliable);
    });
  });

  it('hides the template action when the inbox has no templates synced', () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::Whatsapp' },
      chat: { can_reply: false, status: 'open' },
      templates: [],
    });

    expect(bottomPanel(wrapper).enableWhatsAppTemplates).toBe(false);
    expect(topPanel(wrapper).isReplyRestricted).toBe(false);
  });

  describe('drafts', () => {
    const DRAFTS = {
      'draft-1-REPLY': 'half typed reply',
      'draft-1-NOTE': 'a note',
    };

    it('loads the note draft while a bot owns the conversation', async () => {
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
        drafts: DRAFTS,
      });
      await nextTick();

      expect(editor(wrapper)).toMatchObject({
        editorId: 'draft-1-NOTE',
        modelValue: 'a note',
      });
    });

    it('leaves the saved reply draft intact and restores it on takeover', async () => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
        chat: {
          status: 'pending',
          meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
        },
        drafts: DRAFTS,
      });
      await nextTick();
      expect(store.getters['draftMessages/get']('draft-1-REPLY')).toBe(
        'half typed reply'
      );

      store.commit('selectChat', {
        ...REPLIABLE,
        status: 'open',
        meta: { sender: { id: 2 }, assignee_type: 'User' },
      });
      await nextTick();

      expect(editor(wrapper)).toMatchObject({
        editorId: 'draft-1-REPLY',
        modelValue: 'half typed reply',
      });
    });
  });

  it('offers content templates on Twilio WhatsApp when no bot owns the conversation', () => {
    const { wrapper } = mountWith({
      inbox: { channel_type: 'Channel::TwilioSms', medium: 'whatsapp' },
      chat: { can_reply: true, status: 'open' },
    });

    expect(bottomPanel(wrapper).enableContentTemplates).toBe(true);
  });

  describe('on selecting a conversation', () => {
    const selectChat = async chat => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::WebWidget' },
      });
      store.commit('selectChat', { ...REPLIABLE, id: 99, ...chat });
      await nextTick();
      return { wrapper, store };
    };

    it('switches to note mode when a bot owns a pending conversation', async () => {
      const { wrapper } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
    });

    it('stays in reply mode when a human owns a pending conversation', async () => {
      const { wrapper } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'User' },
      });

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(false);
    });

    it('closes an open template modal when a bot takes over the conversation', async () => {
      const { wrapper, store } = mountWith({
        inbox: { channel_type: 'Channel::Whatsapp' },
      });
      wrapper
        .findComponent({ name: 'ReplyBottomPanel' })
        .vm.$emit('selectWhatsappTemplate');
      await nextTick();
      expect(wrapper.findComponent(SendCenter).props('show')).toBe(true);

      store.commit('selectChat', {
        ...REPLIABLE,
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });
      await nextTick();

      expect(wrapper.findComponent(SendCenter).props('show')).toBe(false);
    });

    it('returns to reply mode once the agent takes over', async () => {
      const { wrapper, store } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });
      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);

      store.commit('selectChat', {
        ...REPLIABLE,
        id: 99,
        status: 'open',
        meta: { sender: { id: 2 }, assignee_type: 'User' },
      });
      await nextTick();

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(false);
      expect(topPanel(wrapper).isReplyRestricted).toBe(false);
      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.REPLY
      );
    });

    it('keeps the agent in note mode after they chose it themselves', async () => {
      const { wrapper } = await selectChat({});
      wrapper
        .findComponent({ name: 'ReplyTopPanel' })
        .vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
      await nextTick();

      expect(bottomPanel(wrapper).isOnPrivateNote).toBe(true);
    });

    it('mirrors the forced note mode into the draftMessages store', async () => {
      const { store } = await selectChat({
        status: 'pending',
        meta: { sender: { id: 2 }, assignee_type: 'AgentBot' },
      });

      expect(store.getters['draftMessages/getReplyEditorMode']).toBe(
        REPLY_EDITOR_MODES.NOTE
      );
    });
  });
  describe('email quote flag', () => {
    const EMAIL_INBOX = {
      channel_type: 'Channel::Email',
      email: 'support@acme.inc',
    };
    const LAST_EMAIL = {
      id: 5,
      message_type: 0,
      content: 'Where is my order?',
      created_at: 1700000000,
      content_attributes: { email: { from: ['priya@example.com'] } },
    };
    const mountEmail = () =>
      mountWith({
        inbox: EMAIL_INBOX,
        chat: REPLIABLE,
        lastEmail: LAST_EMAIL,
        uiSettings: { channel_email_quoted_reply_enabled: true },
      });

    it('flags a reply that ends with the appended thread', () => {
      const { wrapper } = mountEmail();

      const payload = wrapper.vm.getMessagePayload('It ships today.');

      expect(payload.message).toContain('> Where is my order?');
      expect(payload.contentAttributes).toEqual({ email_quote_appended: true });
      wrapper.unmount();
    });

    it('marks the reply as unquoted when the agent disables the thread', () => {
      const { wrapper } = mountWith({
        inbox: EMAIL_INBOX,
        chat: REPLIABLE,
        lastEmail: LAST_EMAIL,
        uiSettings: { channel_email_quoted_reply_enabled: false },
      });

      const payload = wrapper.vm.getMessagePayload('It ships today.');

      expect(payload.message).toBe('It ships today.');
      expect(payload.contentAttributes).toEqual({
        email_quote_appended: false,
      });
      wrapper.unmount();
    });

    it('sends no flag on a private note', async () => {
      const { wrapper } = mountEmail();
      wrapper
        .findComponent({ name: 'ReplyTopPanel' })
        .vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
      await nextTick();

      const payload = wrapper.vm.getMessagePayload('Internal note');

      expect(payload.contentAttributes).toBeUndefined();
      wrapper.unmount();
    });
  });

  describe('cancelling a pending Copilot suggestion', () => {
    it('cancels generation when Escape is pressed', async () => {
      const { wrapper } = mountWith({ chat: REPLIABLE });
      await flushPromises();
      wrapper.vm.copilot.isGenerating.value = true;

      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
      await nextTick();

      expect(wrapper.vm.copilot.isGenerating.value).toBe(false);
      expect(wrapper.vm.copilot.isActive.value).toBe(false);
      wrapper.unmount();
    });

    it('keeps a finished Copilot draft when Escape is pressed', async () => {
      const { wrapper } = mountWith({ chat: REPLIABLE });
      await flushPromises();
      wrapper.vm.copilot.showEditor.value = true;
      wrapper.vm.copilot.generatedContent.value = 'Ready draft';

      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
      await nextTick();

      expect(wrapper.vm.copilot.showEditor.value).toBe(true);
      expect(wrapper.vm.copilot.generatedContent.value).toBe('Ready draft');
      wrapper.unmount();
    });

    it('cancels an in-flight follow-up without discarding the finished draft', async () => {
      const { wrapper } = mountWith({ chat: REPLIABLE });
      await flushPromises();
      wrapper.vm.copilot.showEditor.value = true;
      wrapper.vm.copilot.generatedContent.value = 'Ready draft';
      wrapper.vm.copilot.isGenerating.value = true;
      wrapper.vm.copilot.isContentReady.value = false;

      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
      await nextTick();

      expect(wrapper.vm.copilot.isGenerating.value).toBe(false);
      expect(wrapper.vm.copilot.showEditor.value).toBe(true);
      expect(wrapper.vm.copilot.generatedContent.value).toBe('Ready draft');
      expect(wrapper.vm.copilot.isContentReady.value).toBe(true);
      wrapper.unmount();
    });

    it('does not cancel generation when Escape closes the emoji picker or a modal', async () => {
      const { wrapper } = mountWith({ chat: REPLIABLE });
      await flushPromises();
      wrapper.vm.copilot.isGenerating.value = true;
      wrapper.vm.showEmojiPicker = true;

      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
      await nextTick();

      expect(wrapper.vm.showEmojiPicker).toBe(false);
      expect(wrapper.vm.copilot.isGenerating.value).toBe(true);

      const modal = document.createElement('div');
      modal.className = 'modal-mask';
      document.body.appendChild(modal);
      try {
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
        await nextTick();
        expect(wrapper.vm.copilot.isGenerating.value).toBe(true);
      } finally {
        modal.remove();
      }
      wrapper.unmount();
    });
  });

  describe('catalog button', () => {
    const catalog = wrapper => bottomPanel(wrapper).enableWhatsappCatalog;

    const cloud = {
      channel_type: 'Channel::Whatsapp',
      provider: 'whatsapp_cloud',
    };

    it('hides the catalog and skips prefetch when the account feature is disabled', () => {
      prefetchCatalog.mockClear();
      const { wrapper } = mountWith({ inbox: cloud, catalogEnabled: false });
      expect(catalog(wrapper)).toBe(false);
      expect(prefetchCatalog).not.toHaveBeenCalled();
      wrapper.unmount();
    });

    it('shows on WhatsApp Cloud and nowhere else', () => {
      [{ name: 'WhatsApp Cloud', inbox: cloud }, ...CHANNELS.slice(1)].forEach(
        ({ name, inbox }) => {
          const { wrapper } = mountWith({ inbox });
          expect(catalog(wrapper), name).toBe(name === 'WhatsApp Cloud');
        }
      );
      const { wrapper } = mountWith({
        inbox: { channel_type: 'Channel::Whatsapp', provider: 'default' },
      });
      expect(catalog(wrapper)).toBe(false);
    });

    it('passes the digits-only business number as the catalog link', () => {
      const { wrapper } = mountWith({
        inbox: { ...cloud, phone_number: '+57 300 123-4567' },
      });
      expect(
        wrapper.findComponent({ name: 'WhatsappCatalogModal' }).props()
          .catalogLink
      ).toBe('https://wa.me/c/573001234567');
    });

    it('appends the catalog link to the editor text without sending', async () => {
      const { wrapper } = mountWith({
        inbox: { ...cloud, phone_number: '+573001234567' },
        drafts: { 'draft-1-REPLY': 'previous text' },
      });
      await nextTick();
      wrapper
        .findComponent({ name: 'WhatsappCatalogModal' })
        .vm.$emit('insertLink', 'https://wa.me/c/573001234567');
      await nextTick();
      expect(editor(wrapper).modelValue).toBe(
        'previous text\nhttps://wa.me/c/573001234567'
      );
    });

    it('inserts only the link when the editor is empty', async () => {
      const { wrapper } = mountWith({
        inbox: { ...cloud, phone_number: '+573001234567' },
      });
      wrapper
        .findComponent({ name: 'WhatsappCatalogModal' })
        .vm.$emit('insertLink', 'https://wa.me/c/573001234567');
      await nextTick();
      expect(editor(wrapper).modelValue).toBe('https://wa.me/c/573001234567');
    });

    it('clears the editor on sent without touching the attachments', async () => {
      const { wrapper } = mountWith({
        inbox: { ...cloud, phone_number: '+573001234567' },
        drafts: { 'draft-1-REPLY': 'composer text' },
      });
      await nextTick();
      const attachment = { resource: { name: 'a.png' } };
      await wrapper.setData({ attachedFiles: [attachment] });
      expect(editor(wrapper).modelValue).toBe('composer text');
      wrapper.findComponent({ name: 'WhatsappCatalogModal' }).vm.$emit('sent');
      await nextTick();
      expect(editor(wrapper).modelValue).toBe('');
      expect(wrapper.vm.attachedFiles).toEqual([attachment]);
    });

    it('prefetches the catalog only on WhatsApp Cloud', () => {
      prefetchCatalog.mockClear();
      [
        ...CHANNELS.slice(1),
        { inbox: { ...cloud, provider: 'default' } },
      ].forEach(({ inbox }) => mountWith({ inbox }));
      expect(prefetchCatalog).not.toHaveBeenCalled();

      mountWith({ inbox: cloud });
      expect(prefetchCatalog).toHaveBeenCalledTimes(1);
      expect(prefetchCatalog).toHaveBeenCalledWith(1);
    });

    it('stays visible outside the 24h window and hides on private notes', async () => {
      const { wrapper } = mountWith({
        inbox: cloud,
        chat: { can_reply: false },
      });
      expect(catalog(wrapper)).toBe(true);
      expect(bottomPanel(wrapper).isEditorDisabled).toBe(true);

      wrapper
        .findComponent({ name: 'ReplyTopPanel' })
        .vm.$emit('setReplyMode', REPLY_EDITOR_MODES.NOTE);
      await nextTick();
      expect(catalog(wrapper)).toBe(false);
    });
  });

  describe('inline no-reply note', () => {
    it('shows the no-reply reason inside the reply box and dismisses it on close', async () => {
      const { wrapper } = mountWith({ chat: REPLIABLE });
      await flushPromises();

      wrapper.vm.copilot.noReplyReason.value = 'You already answered.';
      await nextTick();

      const note = wrapper.find('[data-testid="copilot-no-reply-note"]');
      expect(note.exists()).toBe(true);

      await note.find('button').trigger('click');
      await nextTick();

      expect(
        wrapper.find('[data-testid="copilot-no-reply-note"]').exists()
      ).toBe(false);
      wrapper.unmount();
    });
  });
});
