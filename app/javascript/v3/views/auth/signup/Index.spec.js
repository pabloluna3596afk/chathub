import authEn from 'dashboard/i18n/locale/en/auth.json';
import authEs from 'dashboard/i18n/locale/es/auth.json';
import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import { createMemoryHistory, createRouter } from 'vue-router';
import en from 'dashboard/i18n/locale/en/signup.json';
import es from 'dashboard/i18n/locale/es/signup.json';
import loginEn from 'dashboard/i18n/locale/en/login.json';
import loginEs from 'dashboard/i18n/locale/es/login.json';
import AuthSplitLayout from '../../../components/Auth/AuthSplitLayout.vue';
import Signup from './Index.vue';
import { SESSION_STORAGE_KEYS } from 'dashboard/constants/sessionStorage';

describe('Signup page', () => {
  let wrapper;
  let router;
  let store;

  beforeEach(async () => {
    window.chatwootConfig = { allowedLoginMethods: ['email'] };
    store = createStore({
      getters: {
        'globalConfig/get': () => ({
          installationName: 'ChatHub',
          logo: '/logo.svg',
          logoDark: '/logo-dark.svg',
        }),
      },
    });
    router = createRouter({
      history: createMemoryHistory(),
      routes: [
        { path: '/app/auth/signup', component: Signup },
        { path: '/app/login', component: { template: '<div />' } },
      ],
    });
    await router.push('/app/auth/signup');
    await router.isReady();
  });

  afterEach(() => {
    wrapper?.unmount();
    window.chatwootConfig = {};
  });

  it.each(['en', 'es'])(
    'renders the shared layout, existing two-field contract and login link in %s',
    async locale => {
      const messages = { en, es }[locale].REGISTER;
      const i18n = createI18n({
        legacy: false,
        locale,
        messages: {
          en: { ...en, ...loginEn, ...authEn },
          es: { ...es, ...loginEs, ...authEs },
        },
      });
      wrapper = mount(Signup, {
        global: { plugins: [store, router, i18n] },
      });
      expect(wrapper.getComponent(AuthSplitLayout).exists()).toBe(true);
      expect(wrapper.get('[data-testid="auth-marketing-title"]').text()).toBe(
        messages.MARKETING.TITLE
      );
      expect(wrapper.text()).toContain(messages.MARKETING.SUBTITLE);
      expect(wrapper.get('h1').text()).toBe(messages.TITLE);
      expect(wrapper.text()).toContain(messages.HAVE_AN_ACCOUNT);
      expect(wrapper.findAll('input')).toHaveLength(2);
      expect(wrapper.find('select').exists()).toBe(false);
      expect(wrapper.find('[style]').exists()).toBe(false);
      expect(wrapper.find('.border-t').exists()).toBe(false);
      expect(wrapper.get('input[type="email"]').attributes('aria-label')).toBe(
        messages.EMAIL.LABEL
      );
      expect(
        wrapper.get('input[type="password"]').attributes('aria-label')
      ).toBe(messages.PASSWORD.LABEL);
      wrapper.findAll('input').forEach(input => {
        expect(input.classes()).toContain('h-ctl');
      });
      expect(wrapper.findAll('label').map(label => label.text())).toEqual([
        messages.EMAIL.LABEL,
        messages.PASSWORD.LABEL,
      ]);
      const submit = wrapper.get('button[type="submit"]');
      expect(submit.text()).toBe(messages.SUBMIT);
      expect(submit.classes()).toEqual(
        expect.arrayContaining(['h-ctl', 'bg-ctl-primary'])
      );
      expect(wrapper.get('p a[href$="/terms"]').exists()).toBe(true);
      const link = wrapper.get('a[href="/app/login"]');
      expect(link.text()).toBe(messages.SIGN_IN);
      await link.trigger('click');
      await flushPromises();
      expect(router.currentRoute.value.path).toBe('/app/login');
    }
  );

  it('[fila 4] el registro avisa de la conexión pendiente de Shopify y conserva el formulario', async () => {
    window.localStorage.setItem(
      SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION,
      JSON.stringify({ nonce: 'a'.repeat(64), expiresAt: Date.now() + 60000 })
    );
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: { en: { ...en, ...loginEn, ...authEn } },
    });
    wrapper = mount(Signup, { global: { plugins: [store, router, i18n] } });
    await flushPromises();
    window.localStorage.removeItem(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION);
    expect(wrapper.get('[data-testid="shopify-pending"]').text()).toBe(
      loginEn.LOGIN.SHOPIFY_PENDING
    );
    expect(wrapper.findAll('input')).toHaveLength(2);
  });
});
