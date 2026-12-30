import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import ComposeNewConversationForm from './ComposeNewConversationForm.vue';
import MessageEditor from './MessageEditor.vue';
import ActionButtons from './ActionButtons.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useCopilotReply', () => ({
  useCopilotReply: () => ({ isActive: ref(false), reset: vi.fn() }),
}));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));

it.each([
  ['Channel::TwilioSms', 'whatsapp', false],
  ['Channel::TwilioSms', 'sms', true],
  ['Channel::Whatsapp', undefined, false],
  ['Channel::Email', undefined, true],
  ['Channel::WebWidget', undefined, true],
])(
  'waits before offering the %s / %s composer',
  async (channelType, medium, hasEditor) => {
    const formState = {
      message: 'Keep the draft',
      subject: 'Keep the subject',
      ccEmails: '',
      bccEmails: '',
      attachedFiles: [],
    };
    const wrapper = shallowMount(ComposeNewConversationForm, {
      props: {
        formState,
        selectedContact: { id: 7, contactInboxes: [{ id: 12, channelType }] },
        targetInbox: { id: 12, channelType },
        isFetchingInboxes: true,
        contactConversationsUiFlags: {},
        contactsUiFlags: {},
      },
    });
    expect(wrapper.findComponent(MessageEditor).exists()).toBe(false);
    expect(wrapper.getComponent(ActionButtons).props('disableSendButton')).toBe(
      true
    );
    await wrapper.setProps({
      isFetchingInboxes: false,
      targetInbox: { id: 12, channelType, medium },
    });
    expect(wrapper.findComponent(MessageEditor).exists()).toBe(hasEditor);
    expect(wrapper.getComponent(ActionButtons).props('disableSendButton')).toBe(
      false
    );
    expect(formState).toMatchObject({
      message: 'Keep the draft',
      subject: 'Keep the subject',
    });
    wrapper.unmount();
  }
);
