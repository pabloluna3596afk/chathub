import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import { createMemoryHistory, createRouter } from 'vue-router';
import inboxMgmt from 'dashboard/i18n/locale/en/inboxMgmt.json';
import onboarding from 'dashboard/i18n/locale/en/onboarding.json';
import instagramClient from 'dashboard/api/channel/instagramClient';
import { META_RESTRICTION_STATUS_URL } from 'dashboard/constants/globals';
import Facebook from '../channels/Facebook.vue';
import Instagram from '../channels/Instagram.vue';
import Whatsapp from '../channels/Whatsapp.vue';

const mocks = vi.hoisted(() => ({
  runEmbeddedSignup: vi.fn(),
  loginAndFetchPages: vi.fn(),
}));

vi.mock('dashboard/routes/index', () => ({ default: { replace: vi.fn() } }));
vi.mock('dashboard/api/channel/instagramClient', () => ({
  default: { generateAuthorization: vi.fn() },
}));
vi.mock('dashboard/composables/useWhatsappEmbeddedSignup', async () => {
  const { ref } = await import('vue');
  return {
    useWhatsappEmbeddedSignup: () => ({
      isAuthenticating: ref(false),
      runEmbeddedSignup: mocks.runEmbeddedSignup,
    }),
  };
});
vi.mock('dashboard/composables/useFacebookPageConnect', () => ({
  useFacebookPageConnect: () => ({
    preloadSdk: vi.fn(),
    loginAndFetchPages: mocks.loginAndFetchPages,
  }),
}));
vi.mock(
  'dashboard/routes/dashboard/onboarding/inbox-setup/WhatsappGuideDialog.vue',
  () => ({
    __esModule: true,
    default: { emits: ['close'], template: '<div data-testid="guide" />' },
  })
);

const { ADD } = inboxMgmt.INBOX_MGMT;
const TEXT = ADD.META_CONNECT;
const CHANNELS = [
  ['WHATSAPP', Whatsapp, ADD.WHATSAPP.EMBEDDED_SIGNUP.RESTRICTED_WARNING],
  ['INSTAGRAM', Instagram, ADD.INSTAGRAM.RESTRICTED_WARNING],
  ['FACEBOOK', Facebook, ADD.FB.RESTRICTED_WARNING],
];
let wrapper;
let router;

const mountChannel = async (
  component,
  { restricted = false, techProvider = true, query = '' } = {}
) => {
  vi.stubGlobal('chatwootConfig', {
    whatsappAppId: '1',
    metaTechProviderLive: techProvider,
  });
  const store = createStore({
    getters: {
      'accounts/getAccount': () => () => ({ id: 1, features: {} }),
      'accounts/isFeatureEnabledonAccount': () => () => true,
      'globalConfig/get': () => ({}),
      'globalConfig/isOnChatwootCloud': () => false,
      'globalConfig/isMetaInboxCreationDisabled': () => restricted,
      'globalConfig/isMetaMessageSendingDisabled': () => false,
    },
  });
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      {
        path: '/accounts/:accountId/new/:sub_page',
        name: 'channel',
        component: { template: '<div />' },
      },
    ],
  });
  await router.push(`/accounts/1/new/channel${query}`);
  wrapper = mount(component, {
    global: {
      plugins: [
        store,
        router,
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...inboxMgmt, ...onboarding } },
        }),
      ],
      directives: { dompurifyHtml: () => {} },
      stubs: {
        NextButton: false,
        Button: false,
        Twilio: { template: '<div data-testid="twilio" />' },
        WhatsappManualSetup: { template: '<div data-testid="manual" />' },
      },
    },
  });
  await flushPromises();
};

const button = label =>
  wrapper.findAll('button').find(item => item.text() === label);
const link = label => wrapper.findAll('a').find(item => item.text() === label);

describe('Meta channels', () => {
  beforeEach(() => {
    mocks.runEmbeddedSignup.mockReset().mockResolvedValue(null);
    mocks.loginAndFetchPages.mockReset().mockResolvedValue({
      pages: [{ id: '5', name: 'Acme' }],
      userAccessToken: 'user',
    });
    instagramClient.generateAuthorization
      .mockReset()
      .mockReturnValue(new Promise(() => {}));
  });
  afterEach(() => {
    wrapper.unmount();
    vi.unstubAllGlobals();
  });

  it.each(CHANNELS)('lists what %s needs', async (key, component) => {
    await mountChannel(component);
    expect(wrapper.findAll('ul li').map(item => item.text())).toEqual(
      Object.values(TEXT[key].REQUIREMENTS).map(
        ({ TITLE, DETAIL }) => `${TITLE}${DETAIL}`
      )
    );
    expect(wrapper.get('[data-testid="meta-tech-provider"]').text()).toBe(
      TEXT[key].BADGE
    );
  });

  it.each(CHANNELS)(
    'blocks %s and explains why while Meta is restricted',
    async (key, component, warning) => {
      await mountChannel(component, {
        restricted: true,
        query: '?provider=whatsapp',
      });
      expect(wrapper.text()).toContain(warning);
      expect(link(TEXT.STATUS_LINK).attributes('href')).toBe(
        META_RESTRICTION_STATUS_URL
      );
      expect(button(TEXT[key].SUBMIT).element.disabled).toBe(true);
    }
  );

  it('hides the badge until the Tech Provider status is live', async () => {
    await mountChannel(Instagram, { techProvider: false });
    expect(wrapper.find('[data-testid="meta-tech-provider"]').exists()).toBe(
      false
    );
  });

  it('starts the WhatsApp connection', async () => {
    await mountChannel(Whatsapp);
    await button(TEXT.WHATSAPP.SUBMIT).trigger('click');
    expect(mocks.runEmbeddedSignup).toHaveBeenCalledTimes(1);
  });

  it('starts the Instagram connection', async () => {
    await mountChannel(Instagram);
    await button(TEXT.INSTAGRAM.SUBMIT).trigger('click');
    expect(instagramClient.generateAuthorization).toHaveBeenCalledTimes(1);
  });

  it('asks for the Facebook page after the login', async () => {
    await mountChannel(Facebook);
    await button(TEXT.FACEBOOK.SUBMIT).trigger('click');
    await flushPromises();
    expect(mocks.loginAndFetchPages).toHaveBeenCalledTimes(1);
    expect(wrapper.text()).toContain(ADD.FB.CHOOSE_PAGE);
  });

  it('opens and closes the connection guide', async () => {
    await mountChannel(Whatsapp);
    expect(wrapper.find('[data-testid="guide"]').exists()).toBe(false);

    await button(onboarding.ONBOARDING_WHATSAPP.GUIDE.OPEN).trigger('click');
    await vi.waitFor(() =>
      expect(wrapper.find('[data-testid="guide"]').exists()).toBe(true)
    );
    wrapper.findComponent('[data-testid="guide"]').vm.$emit('close');
    await flushPromises();
    expect(wrapper.find('[data-testid="guide"]').exists()).toBe(false);
  });

  it.each([
    ['TWILIO', 'twilio', 'twilio'],
    ['MANUAL', 'whatsapp_manual', 'manual'],
  ])('leads to %s from a link', async (key, provider, screen) => {
    await mountChannel(Whatsapp);
    await link(TEXT.WHATSAPP[key].LINK).trigger('click');
    await flushPromises();
    expect(router.currentRoute.value.query.provider).toBe(provider);
    expect(wrapper.find(`[data-testid="${screen}"]`).exists()).toBe(true);
  });
});
