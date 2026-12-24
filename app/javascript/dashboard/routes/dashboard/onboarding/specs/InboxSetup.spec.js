import authEn from 'dashboard/i18n/locale/en/auth.json';
import authEs from 'dashboard/i18n/locale/es/auth.json';
import { flushPromises, mount } from '@vue/test-utils';
import { reactive } from 'vue';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import { createMemoryHistory, createRouter } from 'vue-router';
import OnboardingAPI from 'dashboard/api/onboarding';
import CaptainInboxes from 'dashboard/api/captain/inboxes';
import accounts from 'dashboard/store/modules/accounts';
import en from 'dashboard/i18n/locale/en/onboarding.json';
import es from 'dashboard/i18n/locale/es/onboarding.json';
import OnboardingShell from '../shared/OnboardingShell.vue';
import { useWhatsappEmbeddedSignup } from 'dashboard/composables/useWhatsappEmbeddedSignup';
import WhatsappGuideDialog from '../inbox-setup/WhatsappGuideDialog.vue';
import InboxSetup from '../InboxSetup.vue';

vi.mock('dashboard/api/onboarding');
vi.mock('dashboard/api/captain/inboxes');
vi.mock('dashboard/composables/useWhatsappEmbeddedSignup');
vi.mock('dashboard/composables', () => ({
  useTrack: vi.fn(),
  useAlert: vi.fn(),
}));

const openDialog = vi.fn();
const DialogStub = {
  setup(_, { expose }) {
    expose({ open: openDialog });
  },
  template:
    '<div><slot name="channels" :channels="[{ type: \'website\', labelKey: \'Website\', inbox: { channel_type: \'Channel::WebWidget\' } }]" :connect="connect"/></div>',
  methods: { connect: openDialog },
};
const credentials = {
  code: 'code',
  waba_id: 'waba',
  business_id: '',
  phone_number_id: '',
  is_coexistence: true,
};
const connected = {
  id: 7,
  name: 'Acme WhatsApp',
  phone_number: '+593999999999',
  channel_type: 'Channel::Whatsapp',
};
const originalClipboard = Object.getOwnPropertyDescriptor(
  navigator,
  'clipboard'
);

describe('WhatsApp onboarding', () => {
  let wrapper;
  let account;
  let inboxes;
  let router;
  let i18n;
  let options;
  let runEmbeddedSignup;
  let createWhatsapp;
  let fetchInboxes;
  let setUser;
  let restricted;
  let cloud;
  let featureEnabled;

  beforeEach(async () => {
    vi.stubGlobal('innerWidth', 1280);
    vi.spyOn(navigator, 'userAgent', 'get').mockReturnValue('Desktop');
    window.chatwootConfig = {
      whatsappAppId: 'app',
      whatsappConfigurationId: 'config',
    };
    account = reactive({
      id: 1,
      custom_attributes: {
        onboarding_version: 2,
        onboarding_step: 'inbox_setup',
      },
    });
    inboxes = reactive([]);
    restricted = false;
    cloud = false;
    featureEnabled = true;
    runEmbeddedSignup = vi.fn().mockResolvedValue(credentials);
    useWhatsappEmbeddedSignup.mockReturnValue({ runEmbeddedSignup });
    createWhatsapp = vi.fn().mockResolvedValue(connected);
    fetchInboxes = vi.fn();
    setUser = vi.fn();
    const store = createStore({
      getters: {
        'accounts/getAccount': () => () => account,
        'accounts/isFeatureEnabledonAccount': () => () => featureEnabled,
        'globalConfig/get': () => ({
          installationName: 'ChatHub',
          logo: '/logo.svg',
        }),
        'globalConfig/isOnChatwootCloud': () => cloud,
        'globalConfig/isMetaInboxCreationDisabled': () => restricted,
        'inboxes/getInboxes': () => inboxes,
      },
      actions: {
        'accounts/finishOnboarding': accounts.actions.finishOnboarding,
        'inboxes/createWhatsAppEmbeddedSignup': (_, params) =>
          createWhatsapp(params),
        'inboxes/get': () => fetchInboxes(),
        setUser,
      },
      mutations: {
        SET_ACCOUNT_UI_FLAG: vi.fn(),
        EDIT_ACCOUNT: (_, updated) => Object.assign(account, updated),
      },
    });
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        'onboarding_account_details',
        'onboarding_inbox_setup',
        'onboarding_assistant',
        'home',
      ].map(name => ({
        path: `/accounts/:accountId/${name}`,
        name,
        component: { template: '<div />' },
      })),
    });
    await router.push({
      name: 'onboarding_inbox_setup',
      params: { accountId: 1 },
    });
    i18n = createI18n({
      legacy: false,
      locale: 'es',
      messages: { en: { ...en, ...authEn }, es: { ...es, ...authEs } },
    });
    options = {
      global: {
        plugins: [store, router, i18n],
        stubs: {
          InboxChannelsDialog: DialogStub,
          AssistantPreview: true,
          LegacyInboxSetup: { template: '<div data-testid="legacy" />' },
        },
      },
    };
    OnboardingAPI.getAssistant.mockResolvedValue({
      data: { available: true, assistant: { id: 42, inbox_ids: [] } },
    });
    CaptainInboxes.create.mockResolvedValue({});
    OnboardingAPI.update.mockResolvedValue({
      data: { id: 1, custom_attributes: { onboarding_version: 2 } },
    });
  });

  afterEach(() => {
    wrapper?.unmount();
    delete window.chatwootConfig;
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
    if (originalClipboard)
      Object.defineProperty(navigator, 'clipboard', originalClipboard);
    else delete navigator.clipboard;
  });

  it.each(['en', 'es'])(
    'shows the final step, live preview and configured WhatsApp connection in %s',
    async lang => {
      i18n.global.locale.value = lang;
      wrapper = mount(InboxSetup, options);
      await flushPromises();
      expect(
        wrapper.get('[role="progressbar"]').attributes('aria-valuenow')
      ).toBe('3');
      expect(
        wrapper.get('[role="progressbar"]').attributes('aria-valuemax')
      ).toBe('3');
      expect(
        wrapper.get('[data-testid="connection-steps"]').findAll('li')
      ).toHaveLength(3);
      expect(wrapper.get('[data-testid="primary"]').text()).toBe(
        { en, es }[lang].ONBOARDING_WHATSAPP.CONNECT
      );
      expect(wrapper.get('[data-testid="skip"]').text()).toBe(
        { en, es }[lang].ONBOARDING_THREE.SKIP
      );
    }
  );

  it('connects through the existing Meta flow and assigns the existing assistant only on explicit continuation', async () => {
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="primary"]').trigger('click');
    await flushPromises();
    expect(createWhatsapp).toHaveBeenCalledWith(credentials);
    expect(wrapper.text()).toContain(connected.name);
    expect(CaptainInboxes.create).not.toHaveBeenCalled();
    await wrapper.get('[data-testid="primary"]').trigger('click');
    await flushPromises();
    expect(CaptainInboxes.create).toHaveBeenCalledWith({
      assistantId: 42,
      inboxId: connected.id,
    });
    expect(OnboardingAPI.update).toHaveBeenCalledWith({
      onboarding_step: 'inbox_setup',
      inbox_setup_result: 'whatsapp_connected',
    });
    expect(router.currentRoute.value.name).toBe('home');
  });

  it('enters the inbox directly when deferred, without connecting or activating an assistant', async () => {
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="skip"]').trigger('click');
    await flushPromises();
    expect(OnboardingAPI.update).toHaveBeenCalledWith({
      onboarding_step: 'inbox_setup',
      inbox_setup_result: 'skipped',
    });
    expect(CaptainInboxes.create).not.toHaveBeenCalled();
    expect(runEmbeddedSignup).not.toHaveBeenCalled();
    expect(router.currentRoute.value.name).toBe('home');
  });

  it.each([
    'whatsappAppId',
    'whatsappConfigurationId',
    'restriction',
    'feature',
  ])('keeps continuation available when WhatsApp lacks %s', async missing => {
    if (missing === 'restriction') restricted = true;
    else if (missing === 'feature') {
      cloud = true;
      featureEnabled = false;
    } else delete window.chatwootConfig[missing];
    wrapper = mount(InboxSetup, options);
    await flushPromises();
    expect(wrapper.find('[data-testid="primary"]').exists()).toBe(false);
    expect(wrapper.text()).toContain(es.ONBOARDING_WHATSAPP.UNAVAILABLE);
    expect(wrapper.get('h1').text()).toBe(
      es.ONBOARDING_WHATSAPP.TITLE_UNAVAILABLE
    );
    await wrapper.get('[data-testid="skip"]').trigger('click');
    await flushPromises();
    expect(router.currentRoute.value.name).toBe('home');
  });

  it.each(['sdk', 'api', 'cancelled'])(
    'keeps the guide and deferral working after %s',
    async failure => {
      if (failure === 'sdk')
        runEmbeddedSignup.mockRejectedValue(new Error('SDK error'));
      if (failure === 'api')
        createWhatsapp.mockRejectedValue(new Error('Provider error'));
      if (failure === 'cancelled') runEmbeddedSignup.mockResolvedValue(null);
      wrapper = mount(InboxSetup, options);
      await wrapper.get('[data-testid="primary"]').trigger('click');
      await flushPromises();
      expect(wrapper.find('[data-testid="connection-guide"]').exists()).toBe(
        true
      );
      expect(wrapper.get('[data-testid="skip"]').element.disabled).toBe(false);
      expect(wrapper.text()).not.toContain('SDK error');
      expect(wrapper.text()).not.toContain('Provider error');
    }
  );

  it('opens the existing channel flow from an inline channel row', async () => {
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="channel-website"]').trigger('click');
    expect(openDialog).toHaveBeenCalledWith('website');
  });

  it('keeps a connected inbox after a save failure and reconciles an already assigned assistant', async () => {
    inboxes.push(connected);
    OnboardingAPI.update.mockRejectedValueOnce(new Error('network'));
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="primary"]').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain(es.ONBOARDING_WHATSAPP.COMPLETION_ERROR);
    OnboardingAPI.getAssistant.mockResolvedValue({
      data: { assistant: { id: 42, inbox_ids: [connected.id] } },
    });
    await wrapper.get('[data-testid="primary"]').trigger('click');
    await flushPromises();
    expect(CaptainInboxes.create).toHaveBeenCalledTimes(1);
    expect(router.currentRoute.value.name).toBe('home');
  });

  it('allows deferral when an existing inbox cannot be assigned to the assistant', async () => {
    inboxes.push(connected);
    CaptainInboxes.create.mockRejectedValue(new Error('occupied'));
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="primary"]').trigger('click');
    await flushPromises();
    expect(OnboardingAPI.update).not.toHaveBeenCalled();
    await wrapper.get('[data-testid="skip"]').trigger('click');
    await flushPromises();
    expect(router.currentRoute.value.name).toBe('home');
  });

  it('prevents duplicate completion and connection requests', async () => {
    runEmbeddedSignup.mockReturnValue(new Promise(() => {}));
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="primary"]').trigger('click');
    await wrapper.get('[data-testid="primary"]').trigger('click');
    expect(runEmbeddedSignup).toHaveBeenCalledOnce();
    OnboardingAPI.update.mockReturnValue(new Promise(() => {}));
    await wrapper.get('[data-testid="skip"]').trigger('click');
    await wrapper.get('[data-testid="skip"]').trigger('click');
    expect(OnboardingAPI.update).toHaveBeenCalledOnce();
  });

  it.each([
    [390, true],
    [1280, false],
  ])(
    'offers the existing mobile notice at %s pixels',
    async (width, expected) => {
      vi.stubGlobal('innerWidth', width);
      wrapper = mount(InboxSetup, options);
      expect(wrapper.find('[data-testid="mobile-notice"]').exists()).toBe(
        expected
      );
    }
  );

  it('loads the real guide on demand and closes it', async () => {
    options.global.stubs.Dialog = {
      template: '<div><slot/></div>',
      methods: { open: vi.fn() },
    };
    wrapper = mount(InboxSetup, options);
    await wrapper.get('[data-testid="connection-guide"]').trigger('click');
    await vi.dynamicImportSettled();
    await flushPromises();
    expect(wrapper.getComponent(WhatsappGuideDialog).text()).toContain(
      es.ONBOARDING_WHATSAPP.GUIDE.STEPS.VERIFY
    );
    wrapper.getComponent(WhatsappGuideDialog).vm.$emit('close');
    await flushPromises();
    expect(wrapper.findComponent(WhatsappGuideDialog).exists()).toBe(false);
  });

  it('keeps the legacy screen for accounts without a version', () => {
    delete account.custom_attributes.onboarding_version;
    wrapper = mount(InboxSetup, options);
    expect(wrapper.find('[data-testid="legacy"]').exists()).toBe(true);
    expect(wrapper.findComponent(OnboardingShell).exists()).toBe(false);
  });
});
