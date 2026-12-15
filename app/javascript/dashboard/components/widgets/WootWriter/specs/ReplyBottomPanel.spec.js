import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { ref, shallowRef } from 'vue';
import FileUpload from 'vue-upload-component';
import {
  CONVERSATION_DROP_TARGET,
  CONVERSATION_FILE_DROP,
} from 'dashboard/composables/useConversationFileDrop';
import ReplyBottomPanel from '../ReplyBottomPanel.vue';
import RecordingBar from '../RecordingBar.vue';
import ComposerOverflowMenu from '../ComposerOverflowMenu.vue';

describe('composer toolbar', () => {
  let wrapper;
  let observers;
  let phone;
  beforeEach(() => {
    phone = false;
    observers = [];
    vi.stubGlobal(
      'matchMedia',
      vi.fn(query => ({
        matches: phone && query === '(max-width: 767px)',
        media: query,
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      }))
    );
    vi.stubGlobal(
      'ResizeObserver',
      class {
        constructor(fn) {
          this.callback = fn;
          this.observe = vi.fn();
          this.disconnect = vi.fn();
          observers.push(this);
        }
      }
    );
    vi.spyOn(HTMLElement.prototype, 'offsetWidth', 'get').mockImplementation(
      function width() {
        return this.dataset.toolbarItem ? 32 : 0;
      }
    );
  });
  afterEach(() => {
    wrapper?.unmount();
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });
  const render = (props = {}, provide = {}) =>
    mount(ReplyBottomPanel, {
      props: {
        conversationId: 1,
        portalSlug: 'help',
        showFileUpload: true,
        showAudioRecorder: true,
        inbox: { channel_type: 'Channel::Whatsapp' },
        enableWhatsAppTemplates: true,
        sendButtonText: 'Send',
        ...props,
      },
      global: {
        provide,
        plugins: [
          createStore({
            getters: {
              getCurrentAccountId: () => 1,
              'accounts/isFeatureEnabledonAccount': () => () => true,
              getUISettings: () => ({}),
            },
          }),
        ],
        mocks: { $t: key => key },
        stubs: {
          NextButton: false,
          RequestContactInfoButton: { template: '<button>Contact</button>' },
          VideoCallButton: true,
          FluentIcon: true,
        },
      },
    });

  it('renders one catalog action and emits one selection', async () => {
    wrapper = render({ enableWhatsappCatalog: true });
    await flushPromises();
    const actions = wrapper.findAll('[data-toolbar-item="catalog"]');
    expect(actions).toHaveLength(1);
    await actions[0].find('button').trigger('click');
    expect(wrapper.emitted('selectCatalog')).toHaveLength(1);
    await wrapper.setProps({ enableWhatsappCatalog: false });
    expect(wrapper.find('[data-toolbar-item="catalog"]').exists()).toBe(false);
  });

  it('hides and restores the real toolbar on mobile while keeping desktop visible', async () => {
    wrapper = render();
    const row = wrapper.get('.flex.items-center.gap-2');
    expect(row.classes()).not.toContain('max-md:hidden');
    await wrapper.setProps({ hideOnMobile: true });
    expect(row.classes()).toContain('max-md:hidden');
    expect(row.classes()).not.toContain('hidden');
    await wrapper.setProps({ hideOnMobile: false });
    expect(row.classes()).not.toContain('max-md:hidden');
  });

  it('orders eligible tools and lists exactly the hidden ones, retaining FileUpload', async () => {
    wrapper = render();
    await flushPromises();
    observers
      .find(
        observer =>
          observer.observe.mock.calls[0]?.[0] ===
          wrapper.get('.left-wrap').element
      )
      .callback([{ contentRect: { width: 400 } }]);
    await flushPromises();
    expect(wrapper.findComponent(ComposerOverflowMenu).exists()).toBe(false);
    expect(
      wrapper
        .findAll('[data-toolbar-item]')
        .map(item => item.attributes('data-toolbar-item'))
    ).toEqual([
      'attach',
      'template',
      'audio',
      'emoji',
      'contact',
      'article',
      'signature',
    ]);
    const input = wrapper.get('input[type="file"]').element;
    observers
      .find(
        observer =>
          observer.observe.mock.calls[0]?.[0] ===
          wrapper.get('.left-wrap').element
      )
      .callback([{ contentRect: { width: 32 } }]);
    await flushPromises();
    expect(wrapper.get('input[type="file"]').element).toBe(input);
    expect(
      wrapper
        .findComponent(ComposerOverflowMenu)
        .props('items')
        .map(item => item.key)
    ).toEqual([
      'attach',
      'template',
      'audio',
      'emoji',
      'contact',
      'article',
      'signature',
    ]);
    await wrapper.get('[data-composer-shortcut="canned"]').trigger('click');
    expect(wrapper.emitted('selectCannedResponse')).toHaveLength(1);
  });

  it('matches the other toolbar buttons and keeps both shortcuts outside overflow', async () => {
    wrapper = render({ enableMacros: true });
    await flushPromises();
    const shortcuts = wrapper.findAll('[data-composer-shortcut]');
    const attachButton = wrapper.get('[data-toolbar-item="attach"] button');
    expect(shortcuts).toHaveLength(2);
    shortcuts.forEach(button => {
      expect(button.isVisible()).toBe(true);
      expect(button.attributes('aria-label')).toBeTruthy();
      expect(
        new Set(button.classes().filter(className => className !== 'shrink-0'))
      ).toEqual(new Set(attachButton.classes()));
      expect(button.element.closest('.left-wrap')).toBeNull();
    });
    expect(shortcuts[0].find('.i-lucide-message-square-quote').exists()).toBe(
      true
    );
    expect(shortcuts[1].find('.i-lucide-toy-brick').exists()).toBe(true);
    await shortcuts[1].trigger('click');
    expect(wrapper.emitted('selectMacro')).toHaveLength(1);
    await wrapper.setProps({ isEditorDisabled: true });
    expect(wrapper.find('[data-composer-shortcut]').exists()).toBe(false);
  });

  it('keeps API Send disabled without a template action', () => {
    wrapper = render({
      inbox: { channel_type: 'Channel::Api' },
      isEditorDisabled: true,
      isSendDisabled: true,
      enableWhatsAppTemplates: false,
    });
    expect(
      wrapper.get('.right-wrap button').attributes('disabled')
    ).toBeDefined();
  });

  it('receives actual image and PDF drop events on the panel and ignores siblings', async () => {
    const panel = document.createElement('div');
    const sibling = document.createElement('div');
    document.body.append(panel, sibling);
    const onFileUpload = vi.fn();
    wrapper = render(
      { onFileUpload },
      { [CONVERSATION_DROP_TARGET]: ref(panel) }
    );
    await flushPromises();
    const uploader = wrapper.getComponent(FileUpload);
    expect(uploader.vm.dropElement).toBe(panel);
    const files = [
      new File(['image'], 'photo.png', { type: 'image/png' }),
      new File(['pdf'], 'catalogue.pdf', { type: 'application/pdf' }),
    ];
    const outside = new Event('drop', { bubbles: true, cancelable: true });
    Object.defineProperty(outside, 'dataTransfer', {
      value: { files, types: ['Files'] },
    });
    sibling.dispatchEvent(outside);
    expect(outside.defaultPrevented).toBe(false);
    expect(onFileUpload).not.toHaveBeenCalled();
    const enter = new Event('dragenter', { bubbles: true });
    Object.defineProperty(enter, 'dataTransfer', {
      value: { files, types: ['Files'] },
    });
    panel.dispatchEvent(enter);
    await flushPromises();
    expect(panel.querySelector('[role="status"]')).not.toBeNull();
    const drop = new Event('drop', { bubbles: true, cancelable: true });
    Object.defineProperty(drop, 'dataTransfer', {
      value: { files, types: ['Files'] },
    });
    panel.dispatchEvent(drop);
    await flushPromises();
    expect(drop.defaultPrevented).toBe(true);
    expect(onFileUpload.mock.calls.map(([file]) => file.file)).toEqual(files);
    expect(panel.querySelector('[role="status"]')).toBeNull();
    wrapper.unmount();
    panel.remove();
    sibling.remove();
  });

  it('keeps a real root and uploader across recording, disabling drop in the new conversation modal', async () => {
    wrapper = render();
    await flushPromises();
    const uploader = wrapper.getComponent(FileUpload).vm;
    expect(wrapper.element).toBeInstanceOf(HTMLElement);
    expect(uploader.dropElement).toBe(wrapper.element);
    await wrapper.setProps({ isRecordingAudio: true });
    expect(wrapper.getComponent(FileUpload).vm).toBe(uploader);
    expect(uploader.dropElement).toBeNull();
    await wrapper.setProps({
      isRecordingAudio: false,
      newConversationModalActive: true,
    });
    expect(uploader.dropElement).toBeNull();
    const picker = vi.spyOn(wrapper.get('input[type="file"]').element, 'click');
    await wrapper.get('[data-toolbar-item="attach"] button').trigger('click');
    expect(picker).toHaveBeenCalledOnce();
    await wrapper.setProps({ newConversationModalActive: false });
    expect(uploader.dropElement).toBe(wrapper.element);
  });

  it('waits for the destination composer and consumes row files once using its upload limits', async () => {
    const file = new File(['pdf'], 'catalogue.pdf', {
      type: 'application/pdf',
    });
    const pendingDrop = shallowRef({ conversationId: 2, files: [file] });
    const onFileUpload = vi.fn();
    wrapper = render(
      { onFileUpload, enableMultipleFileUpload: false },
      { [CONVERSATION_FILE_DROP]: { pendingDrop } }
    );
    await flushPromises();
    expect(onFileUpload).not.toHaveBeenCalled();
    await wrapper.setProps({ conversationId: 2 });
    await flushPromises();
    expect(pendingDrop.value).toBeNull();
    expect(onFileUpload).toHaveBeenCalledOnce();
    expect(onFileUpload.mock.calls[0][0].file).toBe(file);
    await wrapper.setProps({ conversationId: 1 });
    await wrapper.setProps({ conversationId: 2 });
    expect(onFileUpload).toHaveBeenCalledOnce();
  });

  it('replaces the row during recording and cancels through the discard handler', async () => {
    const cancel = vi.fn();
    const send = vi.fn();
    wrapper = render({
      isRecordingAudio: true,
      toggleAudioRecorder: cancel,
      onSend: send,
      recordingAudioDurationText: '00:12',
    });
    expect(wrapper.find('.left-wrap').isVisible()).toBe(false);
    const recording = wrapper.getComponent(RecordingBar);
    expect(recording.findAll('button')).toHaveLength(3);
    expect(recording.text()).toContain('00:12');
    await recording.get('button').trigger('click');
    expect(cancel).toHaveBeenCalledOnce();
    expect(send).not.toHaveBeenCalled();
  });

  it.each([
    ['', 'i-ph-stop'],
    ['stopped', 'i-ph-play'],
    ['paused', 'i-ph-play'],
    ['playing', 'i-ph-pause'],
  ])(
    'keeps playback and Send in the recording row for %s',
    async (state, icon) => {
      const playPause = vi.fn();
      const send = vi.fn();
      wrapper = render({
        isRecordingAudio: true,
        recordingAudioState: state,
        recordingAudioDurationText: '',
        toggleAudioRecorderPlayPause: playPause,
        onSend: send,
      });
      const recording = wrapper.getComponent(RecordingBar);
      expect(recording.text()).toContain('00:00');
      expect(recording.props('playStopIcon')).toBe(icon);
      const buttons = recording.findAll('button');
      await buttons[1].trigger('click');
      expect(playPause).toHaveBeenCalledOnce();
      await buttons[2].trigger('click');
      expect(send).toHaveBeenCalledOnce();
      await wrapper.setProps({ isSendDisabled: true });
      await buttons[2].trigger('click');
      expect(send).toHaveBeenCalledOnce();
    }
  );
});
