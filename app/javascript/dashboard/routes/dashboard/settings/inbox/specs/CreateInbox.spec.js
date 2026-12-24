import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import { createMemoryHistory, createRouter } from 'vue-router';
import inboxMgmt from 'dashboard/i18n/locale/en/inboxMgmt.json';
import settings from 'dashboard/i18n/locale/en/settings.json';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import AddAgents from '../AddAgents.vue';
import ChannelList from '../ChannelList.vue';
import InboxChannels from '../InboxChannels.vue';
import Sms from '../channels/Sms.vue';
import Website from '../channels/Website.vue';

vi.mock('@amplitude/analytics-browser', () => ({}));
vi.mock('dashboard/routes/index', () => ({ default: { replace: vi.fn() } }));
vi.mock('shared/components/GreetingsEditor.vue', () => ({
  default: { template: '<div data-testid="greeting-editor" />' },
}));
vi.mock('dashboard/components-next/Editor/Editor.vue', () => ({
  default: { template: '<div />' },
}));

const ADD = inboxMgmt.INBOX_MGMT.ADD;
const originalConfig = window.chatwootConfig;
let wrapper;
let router;
let dispatch;

const mountStep = async (component, path = '/app/accounts/1/new') => {
  dispatch = vi.fn(() => Promise.resolve({ id: 9 }));
  const store = createStore({
    getters: {
      getCurrentAccountId: () => 1,
      'accounts/getAccount': () => () => ({
        id: 1,
        features: { channel_website: true, channel_email: true },
      }),
      'accounts/isFeatureEnabledonAccount': () => () => true,
      'globalConfig/get': () => ({}),
      'globalConfig/isOnChatwootCloud': () => false,
      'inboxes/getUIFlags': () => ({}),
      'agents/getAgents': () => [{ id: 3, name: 'Ana' }],
    },
  });
  store.dispatch = dispatch;
  const stub = { template: '<div />' };
  router = createRouter({
    history: createMemoryHistory(),
    routes: [
      ['new', 'settings_inbox_new'],
      ['new/:sub_page', 'settings_inboxes_page_channel'],
      ['new/:inbox_id/agents', 'settings_inboxes_add_agents'],
      ['new/:inbox_id/finish', 'settings_inbox_finish'],
    ].map(([route, name]) => ({
      path: `/app/accounts/:accountId/${route}`,
      name,
      component: stub,
    })),
  });
  await router.push(path);
  wrapper = mount(component, {
    global: {
      plugins: [
        store,
        router,
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...inboxMgmt, ...settings } },
        }),
      ],
      directives: { dompurifyHtml: () => {}, tooltip: () => {} },
      stubs: {
        NextButton: false,
        'woot-color-picker': true,
        'woot-loading-state': true,
      },
    },
  });
  await flushPromises();
};

describe('Create inbox', () => {
  beforeEach(() => {
    window.chatwootConfig = {};
  });
  afterEach(() => {
    wrapper.unmount();
    window.chatwootConfig = originalConfig;
  });

  it('lists the channels in rows and says which ones are unavailable', async () => {
    await mountStep(ChannelList);
    const row = title =>
      wrapper.findAll('button').find(button => button.text().includes(title));
    const website = row(ADD.AUTH.CHANNEL.WEBSITE.TITLE);
    const facebook = row(ADD.AUTH.CHANNEL.FACEBOOK.TITLE);

    expect(website.text()).toContain(ADD.AUTH.CHANNEL.WEBSITE.DESCRIPTION);
    expect(website.text()).toContain(ADD.AUTH.CONNECT);
    expect(facebook.text()).toContain(ADD.AUTH.UNAVAILABLE);
    expect(facebook.element.disabled).toBe(true);
    expect(facebook.classes()).toContain('order-last');

    await website.trigger('click');
    await flushPromises();
    expect(router.currentRoute.value.params.sub_page).toBe('website');
  });

  it('marks the step on screen', async () => {
    await mountStep(InboxChannels, '/app/accounts/1/new/5/agents');
    expect(wrapper.findAll('ol li')).toHaveLength(4);
    expect(wrapper.get('[aria-current="step"]').text()).toContain(
      inboxMgmt.INBOX_MGMT.CREATE_FLOW.AGENT.TITLE
    );
  });

  it('opens the agents list only when asked for', async () => {
    await mountStep(AddAgents, '/app/accounts/1/new/5/agents');
    const selector = wrapper.getComponent(TagInput);
    expect(selector.text()).not.toContain('Ana');
    await selector.get('input').trigger('focus');
    expect(selector.text()).toContain('Ana');
  });

  it('sends the greeting chosen with the checkbox', async () => {
    await mountStep(Website, '/app/accounts/1/new/website');
    expect(wrapper.find('select').exists()).toBe(false);
    const [name, url] = wrapper.findAll('input[type="text"]');
    await name.setValue('Tienda');
    await url.setValue('tienda.com');
    await wrapper.get('input[name="greeting_enabled"]').setValue(true);
    expect(wrapper.find('[data-testid="greeting-editor"]').exists()).toBe(true);
    await wrapper.get('form').trigger('submit');
    expect(dispatch).toHaveBeenCalledWith(
      'inboxes/createWebsiteChannel',
      expect.objectContaining({ name: 'Tienda', greeting_enabled: true })
    );
  });

  it('switches the SMS provider without a native select', async () => {
    await mountStep(Sms, '/app/accounts/1/new/sms');
    expect(wrapper.find('select').exists()).toBe(false);
    expect(wrapper.text()).toContain(ADD.TWILIO.ACCOUNT_SID.LABEL);
    await wrapper.findAll('[role="tab"]')[1].trigger('click');
    expect(wrapper.text()).toContain(ADD.SMS.BANDWIDTH.ACCOUNT_ID.LABEL);
  });
});
