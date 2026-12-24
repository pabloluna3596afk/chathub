import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import { createMemoryHistory, createRouter } from 'vue-router';
import inboxMgmt from 'dashboard/i18n/locale/en/inboxMgmt.json';
import general from 'dashboard/i18n/locale/en/general.json';
import ChannelCard from 'dashboard/components/widgets/ChannelCard.vue';
import ChannelList from '../ChannelList.vue';

const { PICKER, HINT, CHANNEL } = inboxMgmt.INBOX_MGMT.ADD.AUTH;
const ALL_FEATURES = {
  channel_website: true,
  channel_facebook: true,
  channel_email: true,
  channel_instagram: true,
  channel_tiktok: true,
  channel_voice: true,
};
const ALL_CONFIG = { fbAppId: '1', instagramAppId: '2', tiktokAppId: '3' };
const originalConfig = window.chatwootConfig;
let wrapper;
let router;

const mountList = async ({
  features = ALL_FEATURES,
  config = ALL_CONFIG,
  globalConfig = {},
  isCloud = false,
} = {}) => {
  window.chatwootConfig = config;
  const store = createStore({
    getters: {
      'accounts/getAccount': () => () => ({ id: 1, features }),
      'accounts/isFeatureEnabledonAccount': () => () => true,
      'globalConfig/get': () => globalConfig,
      'globalConfig/isOnChatwootCloud': () => isCloud,
      'globalConfig/isMetaInboxCreationDisabled': () => false,
      'globalConfig/isMetaMessageSendingDisabled': () => false,
    },
  });
  const component = { template: '<div />' };
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/accounts/:accountId/new', name: 'new', component },
      {
        path: '/accounts/:accountId/new/:sub_page',
        name: 'settings_inboxes_page_channel',
        component,
      },
    ],
  });
  await router.push('/accounts/1/new');
  wrapper = mount(ChannelList, {
    global: {
      plugins: [
        store,
        router,
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...inboxMgmt, ...general } },
        }),
      ],
      directives: {
        dompurifyHtml: (el, { value }) => {
          el.textContent = value;
        },
      },
      stubs: {
        'woot-loading-state': { template: '<div data-testid="loading" />' },
      },
    },
  });
};

const titles = () =>
  wrapper.findAllComponents(ChannelCard).map(card => card.props('title'));
const card = title =>
  wrapper
    .findAllComponents(ChannelCard)
    .find(item => item.props('title') === title);
const moreButton = () => wrapper.find('button[aria-expanded]');

describe('ChannelList', () => {
  afterEach(() => {
    wrapper.unmount();
    window.chatwootConfig = originalConfig;
    delete window.$chatwoot;
  });

  it('keeps the main channels first and the rest under more options', async () => {
    await mountList();
    expect(titles()).toEqual(
      [
        'WHATSAPP',
        'INSTAGRAM',
        'FACEBOOK',
        'WEBSITE',
        'EMAIL',
        'TELEGRAM',
        'TIKTOK',
        'SMS',
        'LINE',
        'VOICE',
        'WHATSAPP_CALL',
        'API',
      ].map(key => PICKER[key].TITLE)
    );
    expect(wrapper.text()).toContain(HINT);
  });

  it('hides the channels that are off in the account or the server', async () => {
    await mountList({
      features: { ...ALL_FEATURES, channel_email: false, channel_voice: false },
      config: { fbAppId: '1' },
    });
    expect(titles()).toEqual(
      ['WHATSAPP', 'FACEBOOK', 'WEBSITE', 'TELEGRAM', 'SMS', 'LINE', 'API'].map(
        key => PICKER[key].TITLE
      )
    );
    expect(wrapper.text()).toContain('SMS, Line, and developer connection');
  });

  it('opens and closes more options', async () => {
    await mountList();
    const panel = wrapper.get(`#${moreButton().attributes('aria-controls')}`);
    expect(moreButton().attributes('aria-expanded')).toBe('false');
    expect(panel.element.style.display).toBe('none');

    await moreButton().trigger('click');
    expect(moreButton().attributes('aria-expanded')).toBe('true');
    expect(panel.element.style.display).toBe('');
  });

  it('uses the configured name of the API channel', async () => {
    await mountList({ globalConfig: { apiChannelName: 'Acme Connect' } });
    expect(titles().at(-1)).toBe('Acme Connect');
    expect(wrapper.text()).toContain('and Acme Connect');
  });

  it('asks to contact the administrator when nothing is active', async () => {
    await mountList({ features: {} });
    expect(titles()).toEqual([]);
    expect(moreButton().exists()).toBe(false);
    expect(wrapper.text()).toContain(PICKER.EMPTY);
  });

  it('shows the loading state until the features arrive', async () => {
    await mountList({ features: null });
    expect(wrapper.find('[data-testid="loading"]').exists()).toBe(true);
    expect(wrapper.text()).not.toContain(PICKER.EMPTY);
  });

  it('opens the setup of the chosen channel', async () => {
    await mountList();
    await card(PICKER.WEBSITE.TITLE).trigger('click');
    await flushPromises();
    expect(router.currentRoute.value.params.sub_page).toBe('website');
  });

  it('lets cloud accounts ask for TikTok access', async () => {
    await mountList({
      features: { ...ALL_FEATURES, channel_tiktok: false },
      isCloud: true,
    });
    window.$chatwoot = { toggle: vi.fn() };
    const tiktok = card('TikTok');
    expect(tiktok.text()).toContain(CHANNEL.TIKTOK.ACCESS_REQUEST_DESCRIPTION);

    await tiktok.trigger('click');
    await flushPromises();
    expect(window.$chatwoot.toggle).toHaveBeenCalled();
    expect(router.currentRoute.value.name).toBe('new');
  });
});
