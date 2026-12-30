import { flushPromises, mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import InboxChannelsDialog from '../../inbox-setup/InboxChannelsDialog.vue';

const { connectWhatsapp, connectViaOAuth, closeDialog } = vi.hoisted(() => ({
  connectWhatsapp: vi.fn(),
  connectViaOAuth: vi.fn(),
  closeDialog: vi.fn(),
}));

const { isOnChatwootCloud, isMetaInboxCreationDisabled, isTiktokEnabled } =
  vi.hoisted(() => ({
    isOnChatwootCloud: { value: false },
    isMetaInboxCreationDisabled: { value: false },
    isTiktokEnabled: { value: true },
  }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: getter =>
    getter === 'globalConfig/isOnChatwootCloud'
      ? isOnChatwootCloud
      : { value: { azureAppId: 'azure-app' } },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    isCloudFeatureEnabled: feature =>
      feature !== 'channel_tiktok' || isTiktokEnabled.value,
    isOnChatwootCloud,
    isMetaInboxCreationDisabled,
  }),
}));
vi.mock('../../inbox-setup/useChannelConnect', () => ({
  useChannelConnect: () => ({
    connectViaOAuth,
    connectWhatsapp,
  }),
}));

const mountDialog = (onboardingV2 = false, inboxes = []) =>
  mount(InboxChannelsDialog, {
    props: { inboxes, onboardingV2 },
    slots: {
      channels:
        '<template #channels="{ channels }"><span data-test="alternatives">{{ channels.map(channel => channel.type).join(",") }}</span></template>',
    },
    global: {
      stubs: {
        Dialog: {
          template: '<div><slot /></div>',
          methods: { open() {}, close: closeDialog },
        },
        InboxFacebookForm: { template: '<div data-test="fb-form" />' },
        InboxChannelForm: { template: '<div data-test="channel-form" />' },
        ChannelIcon: true,
        Icon: true,
      },
    },
  });

describe('InboxChannelsDialog channel availability', () => {
  it.each([
    ['website', 'Channel::WebWidget'],
    ['telegram', 'Channel::Telegram'],
    ['line', 'Channel::Line'],
  ])(
    'removes an existing %s from onboarding alternatives',
    async (type, channelType) => {
      const wrapper = mountDialog(true);
      expect(
        wrapper.get('[data-test="alternatives"]').text().split(',')
      ).toContain(type);
      await wrapper.setProps({
        inboxes: [{ id: 1, channel_type: channelType }],
      });
      expect(
        wrapper.get('[data-test="alternatives"]').text().split(',')
      ).not.toContain(type);
      await wrapper.setProps({ inboxes: [] });
      expect(
        wrapper.get('[data-test="alternatives"]').text().split(',')
      ).toContain(type);
    }
  );

  it('preserves existing channels in legacy onboarding alternatives', () => {
    const wrapper = mountDialog(false, [
      { id: 1, channel_type: 'Channel::WebWidget' },
    ]);
    expect(
      wrapper.get('[data-test="alternatives"]').text().split(',')
    ).toContain('website');
  });

  afterEach(() => {
    delete window.chatwootConfig;
    isOnChatwootCloud.value = false;
    isMetaInboxCreationDisabled.value = false;
    isTiktokEnabled.value = true;
  });

  it('opens the Facebook page picker when fbAppId is configured', async () => {
    window.chatwootConfig = { fbAppId: 'fb-app' };
    const wrapper = mountDialog();

    wrapper.vm.open('facebook');
    await nextTick();

    expect(wrapper.find('[data-test="fb-form"]').exists()).toBe(true);
  });

  it('closes WhatsApp signup and returns to the onboarding success screen', async () => {
    window.chatwootConfig = {
      whatsappAppId: 'app',
      whatsappConfigurationId: 'config',
    };
    connectWhatsapp.mockResolvedValue({ id: 7 });
    const wrapper = mountDialog(true);

    await wrapper
      .findAll('button')
      .find(button => button.text().includes('WHATSAPP.TITLE'))
      .trigger('click');
    await flushPromises();

    expect(connectWhatsapp).toHaveBeenCalledOnce();
    expect(closeDialog).toHaveBeenCalledOnce();
    expect(wrapper.emitted('connected')).toHaveLength(1);
  });

  it('keeps the dialog open when WhatsApp signup is cancelled', async () => {
    window.chatwootConfig = {
      whatsappAppId: 'app',
      whatsappConfigurationId: 'config',
    };
    connectWhatsapp.mockResolvedValue(null);
    const wrapper = mountDialog(true);

    await wrapper
      .findAll('button')
      .find(button => button.text().includes('WHATSAPP.TITLE'))
      .trigger('click');
    await flushPromises();

    expect(closeDialog).not.toHaveBeenCalled();
    expect(wrapper.emitted('connected')).toBeUndefined();
  });

  it('preserves the legacy dialog after WhatsApp signup', async () => {
    window.chatwootConfig = {
      whatsappAppId: 'app',
      whatsappConfigurationId: 'config',
    };
    connectWhatsapp.mockResolvedValue({ id: 7 });
    const wrapper = mountDialog();

    await wrapper
      .findAll('button')
      .find(button => button.text().includes('WHATSAPP.TITLE'))
      .trigger('click');
    await flushPromises();

    expect(closeDialog).not.toHaveBeenCalled();
    expect(wrapper.emitted('connected')).toBeUndefined();
  });

  it('shows the grid (not the picker) when fbAppId is missing', async () => {
    window.chatwootConfig = {};
    const wrapper = mountDialog();

    wrapper.vm.open('facebook');
    await nextTick();

    expect(wrapper.find('[data-test="fb-form"]').exists()).toBe(false);
    // The channel grid renders its cards instead.
    expect(wrapper.find('button').exists()).toBe(true);
  });

  it('shows the grid when Meta inbox creation is disabled on Chatwoot Cloud', async () => {
    isOnChatwootCloud.value = true;
    isMetaInboxCreationDisabled.value = true;
    window.chatwootConfig = { fbAppId: 'fb-app' };
    const wrapper = mountDialog();

    wrapper.vm.open('facebook');
    await nextTick();

    expect(wrapper.find('[data-test="fb-form"]').exists()).toBe(false);
    expect(wrapper.find('button').exists()).toBe(true);
  });

  it('shows TikTok as disabled when account access is disabled on Chatwoot Cloud', () => {
    isOnChatwootCloud.value = true;
    isTiktokEnabled.value = false;
    window.chatwootConfig = { tiktokAppId: 'tiktok-app' };
    const wrapper = mountDialog();

    const tiktokButton = wrapper
      .findAll('button')
      .find(button => button.text().includes('TIKTOK.TITLE'));

    expect(tiktokButton.attributes('disabled')).toBeDefined();
    expect(tiktokButton.text()).toContain('SETUP_LATER');
  });
});

describe('InboxChannelsDialog every channel', () => {
  const FULL_CONFIG = {
    fbAppId: 'fb-app',
    instagramAppId: 'ig-app',
    tiktokAppId: 'tt-app',
    googleOAuthClientId: 'google-client',
    whatsappAppId: 'app',
    whatsappConfigurationId: 'config',
  };
  const card = (wrapper, label) =>
    wrapper.findAll('button').find(button => button.text().includes(label));

  beforeEach(() => {
    window.chatwootConfig = { ...FULL_CONFIG };
    connectViaOAuth.mockClear();
    connectWhatsapp.mockReset();
    closeDialog.mockClear();
  });
  afterEach(() => {
    delete window.chatwootConfig;
  });

  [
    ['gmail', 'ONBOARDING_INBOX_SETUP.CHANNELS.GMAIL', 'google'],
    ['outlook', 'ONBOARDING_INBOX_SETUP.CHANNELS.OUTLOOK', 'microsoft'],
    ['instagram', 'INSTAGRAM.TITLE', 'instagram'],
    ['tiktok', 'TIKTOK.TITLE', 'tiktok'],
  ].forEach(([type, label, provider]) => {
    it(`${type}: the grid card and the list row go straight to its authorization`, async () => {
      const wrapper = mountDialog();
      await card(wrapper, label).trigger('click');
      expect(connectViaOAuth).toHaveBeenLastCalledWith(provider);
      expect(wrapper.find('[data-test="channel-form"]').exists()).toBe(false);

      connectViaOAuth.mockClear();
      await wrapper.vm.open(type);
      await flushPromises();
      expect(connectViaOAuth).toHaveBeenCalledExactlyOnceWith(provider);
      expect(wrapper.find('[data-test="channel-form"]').exists()).toBe(false);
    });

    it(`${type}: is not offered when the server has no provider configured`, () => {
      window.chatwootConfig = {};
      const wrapper = mountDialog();
      // Outlook reads the global config; the others read chatwootConfig.
      if (type !== 'outlook') {
        expect(card(wrapper, label)).toBeUndefined();
      }
    });
  });

  ['website', 'telegram', 'line'].forEach(type => {
    it(`${type}: opens its own form from the grid and from the list row`, async () => {
      const labels = {
        website: 'WEBSITE.TITLE',
        telegram: 'TELEGRAM.TITLE',
        line: 'LINE.TITLE',
      };
      const wrapper = mountDialog();
      await card(wrapper, labels[type]).trigger('click');
      expect(wrapper.find('[data-test="channel-form"]').exists()).toBe(true);
      expect(connectViaOAuth).not.toHaveBeenCalled();

      const again = mountDialog();
      again.vm.open(type);
      await nextTick();
      expect(again.find('[data-test="channel-form"]').exists()).toBe(true);
    });
  });

  it('messenger: opens the Facebook page picker from the list row', async () => {
    const wrapper = mountDialog();
    wrapper.vm.open('facebook');
    await nextTick();
    expect(wrapper.find('[data-test="fb-form"]').exists()).toBe(true);
  });

  it('whatsapp: the list row starts the embedded signup, not an empty form', async () => {
    connectWhatsapp.mockResolvedValue(null);
    const wrapper = mountDialog(true);
    await wrapper.vm.open('whatsapp');
    await flushPromises();
    expect(connectWhatsapp).toHaveBeenCalledOnce();
    expect(wrapper.find('[data-test="channel-form"]').exists()).toBe(false);
  });

  ['sms', 'api', 'voice', 'email'].forEach(type => {
    it(`${type}: is shown as set up later and never opens an empty window`, async () => {
      const wrapper = mountDialog();
      const labels = {
        sms: 'SMS.TITLE',
        api: 'API.TITLE',
        voice: 'VOICE.TITLE',
        email: 'ONBOARDING_INBOX_SETUP.CHANNELS.OTHER_EMAIL',
      };
      const button = card(wrapper, labels[type]);
      expect(button.attributes('disabled')).toBeDefined();
      expect(button.text()).toContain('SETUP_LATER');
      await button.trigger('click');
      await wrapper.vm.open(type);
      expect(wrapper.find('[data-test="channel-form"]').exists()).toBe(false);
      expect(connectViaOAuth).not.toHaveBeenCalled();
    });
  });
});
