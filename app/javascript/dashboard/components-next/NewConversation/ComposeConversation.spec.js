import { computed, reactive, nextTick } from 'vue';
import { shallowMount, flushPromises } from '@vue/test-utils';
import ComposeConversation from './ComposeConversation.vue';
import ComposeNewConversationForm from './components/ComposeNewConversationForm.vue';
import { fetchContactableInboxes } from './helpers/composeConversationHelper';

const { getters, dispatch } = vi.hoisted(() => ({
  getters: {},
  dispatch: vi.fn(),
}));

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: key => computed(() => getters.state[key]),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ fetchSignatureFlagFromUISettings: () => false }),
}));
vi.mock('./helpers/composeConversationHelper', async importOriginal => ({
  ...(await importOriginal()),
  fetchContactableInboxes: vi.fn(),
}));

describe('new conversation inbox metadata', () => {
  beforeEach(() => {
    getters.state = reactive({
      'contacts/getContactById': () => null,
      'contacts/getUIFlags': {},
      getCurrentUser: { id: 1 },
      'globalConfig/get': {},
      'contactConversations/getUIFlags': {},
      getMessageSignature: '',
      'inboxes/getInboxes': [],
      'inboxes/getUIFlags': { isFetching: true },
    });
  });

  it.each([
    ['Channel::TwilioSms', 'whatsapp'],
    ['Channel::TwilioSms', 'sms'],
    ['Channel::Whatsapp', undefined],
    ['Channel::Email', undefined],
    ['Channel::WebWidget', undefined],
  ])(
    'updates %s / %s after delayed inbox loading without clearing the draft',
    async (channelType, medium) => {
      fetchContactableInboxes.mockResolvedValue([
        { id: 12, name: 'Inbox', channelType, sourceId: 'contact-source' },
      ]);
      const wrapper = shallowMount(ComposeConversation, {
        global: {
          stubs: {
            Popover: { template: '<div><slot name="content" /></div>' },
          },
        },
      });
      const form = wrapper.getComponent(ComposeNewConversationForm);
      form.vm.$emit('updateSelectedContact', { id: 7, name: 'Marcela' });
      await flushPromises();
      form.props('formState').message = 'Keep this draft';
      form.props('formState').subject = 'Keep this subject';
      form.vm.$emit(
        'updateTargetInbox',
        form.props('selectedContact').contactInboxes[0]
      );
      await nextTick();
      expect(form.props('isFetchingInboxes')).toBe(true);

      getters.state['inboxes/getInboxes'] = [
        {
          id: 12,
          channel_type: channelType,
          medium,
          message_templates: [{ name: 'hello' }],
        },
      ];
      getters.state['inboxes/getUIFlags'].isFetching = false;
      await nextTick();

      expect(form.props('targetInbox')).toMatchObject({
        id: 12,
        medium,
        sourceId: 'contact-source',
        messageTemplates: [{ name: 'hello' }],
      });
      expect(form.props('selectedContact')).toMatchObject({
        id: 7,
        name: 'Marcela',
      });
      expect(form.props('formState')).toMatchObject({
        message: 'Keep this draft',
        subject: 'Keep this subject',
      });
      expect(form.props('isFetchingInboxes')).toBe(false);
      wrapper.unmount();
    }
  );

  it('hydrates a contact supplied by the contact page when metadata arrives', async () => {
    getters.state['contacts/getContactById'] = () => ({
      id: 7,
      name: 'Marcela',
      contactInboxes: [
        {
          inbox: { id: 12, channelType: 'Channel::TwilioSms' },
          sourceId: 'source',
        },
      ],
    });
    const wrapper = shallowMount(ComposeConversation, {
      props: { contactId: '7' },
      global: {
        stubs: { Popover: { template: '<div><slot name="content" /></div>' } },
      },
    });
    const form = wrapper.getComponent(ComposeNewConversationForm);
    form.vm.$emit('updateTargetInbox', { id: 12, medium: undefined });
    await nextTick();
    getters.state['inboxes/getInboxes'] = [
      {
        id: 12,
        medium: 'whatsapp',
        content_templates: { templates: [{ friendly_name: 'hello' }] },
      },
    ];
    getters.state['inboxes/getUIFlags'].isFetching = false;
    await nextTick();
    expect(form.props('targetInbox')).toMatchObject({
      id: 12,
      medium: 'whatsapp',
      sourceId: 'source',
      contentTemplates: { templates: [{ friendlyName: 'hello' }] },
    });
    expect(form.props('formState').message).toBe('');
    wrapper.unmount();
  });
});
