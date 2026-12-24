import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import { createMemoryHistory, createRouter } from 'vue-router';
import login from 'dashboard/i18n/locale/en/login.json';
import signup from 'dashboard/i18n/locale/en/signup.json';
import setNewPassword from 'dashboard/i18n/locale/en/setNewPassword.json';
import resetPasswordEn from 'dashboard/i18n/locale/en/resetPassword.json';
import auth from 'dashboard/i18n/locale/en/auth.json';
import {
  resetPassword,
  setNewPassword as saveNewPassword,
} from '../../api/auth';
import ResetPassword from './reset/password/Index.vue';
import PasswordEdit from './password/Edit.vue';
import AuthSplitLayout from '../../components/Auth/AuthSplitLayout.vue';
import SignupForm from './signup/components/Signup/Form.vue';
import Saml from '../login/Saml.vue';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('../../api/auth', () => ({
  register: vi.fn(),
  resetPassword: vi.fn(),
  setNewPassword: vi.fn(),
}));

describe('shared auth form compatibility', () => {
  const originalChatwootConfig = window.chatwootConfig;
  let wrapper;
  let plugins;

  beforeEach(async () => {
    window.chatwootConfig = { allowedLoginMethods: ['email'] };
    const store = createStore({
      getters: {
        'globalConfig/get': () => ({
          logo: '/logo.svg',
          installationName: 'ChatHub',
          termsURL: 'https://example.com/terms',
          privacyURL: 'https://example.com/privacy',
        }),
      },
    });
    const router = createRouter({
      history: createMemoryHistory(),
      routes: [{ path: '/app/login', component: { template: '<div />' } }],
    });
    await router.push('/app/login');
    await router.isReady();
    const i18n = createI18n({
      legacy: false,
      locale: 'en',
      messages: {
        en: {
          ...login,
          ...signup,
          ...setNewPassword,
          ...resetPasswordEn,
          ...auth,
        },
      },
    });
    plugins = [store, router, i18n];
  });

  afterEach(() => {
    wrapper?.unmount();
    window.chatwootConfig = originalChatwootConfig;
  });

  it.each([
    ['signup', SignupForm],
    ['SAML', Saml],
  ])('uses the same labels, fields and button in %s', (name, view) => {
    wrapper = mount(view, {
      global: { plugins, stubs: { Button: false, NextButton: false } },
    });

    const labels = wrapper.findAll('label');
    expect(labels.length).toBe(view === SignupForm ? 2 : 1);
    labels.forEach(label => {
      expect(label.text()).not.toBe('');
      expect(label.classes('sr-only')).toBe(false);
      const input = wrapper.get(`input[id="${label.attributes('for')}"]`);
      expect(input.classes()).toEqual(
        expect.arrayContaining(['h-ctl', 'bg-ctl-raised'])
      );
    });
    expect(wrapper.get('form button[type="submit"]').classes()).toEqual(
      expect.arrayContaining(['h-ctl', 'bg-ctl-primary'])
    );
  });

  it('shows and hides the signup password', async () => {
    wrapper = mount(SignupForm, {
      global: { plugins, stubs: { Button: false, NextButton: false } },
    });
    const input = wrapper.get('input[name="password"]');
    const button = wrapper.get('button[aria-pressed]');
    await input.setValue('Strong!Password1');
    await button.trigger('click');
    expect(input.attributes('type')).toBe('text');
    await button.trigger('click');
    expect(input.attributes('type')).toBe('password');
    expect(input.element.value).toBe('Strong!Password1');
  });

  it('preserves the SAML POST fields and validation', async () => {
    wrapper = mount(Saml, {
      props: { target: 'mobile' },
      global: { plugins, stubs: { Button: false, NextButton: false } },
    });
    const form = wrapper.get('form');
    expect(wrapper.findComponent(AuthSplitLayout).exists()).toBe(true);
    const input = wrapper.get('input[name="email"]');
    expect(form.attributes('method')).toBe('POST');
    expect(form.attributes('action')).toBe('/api/v1/auth/saml_login');
    expect(wrapper.get('input[name="target"]').element.value).toBe('mobile');
    expect(wrapper.find('input[name="authenticity_token"]').exists()).toBe(
      true
    );
    expect(wrapper.find('button[aria-pressed]').exists()).toBe(false);
    await input.setValue('invalid-email');
    await input.trigger('blur');
    expect(input.classes('error')).toBe(true);
    await input.setValue('agent@example.com');
    await flushPromises();
    expect(input.classes('error')).toBe(false);
  });

  it('sends the reset link and confirms it inside the shared layout', async () => {
    resetPassword.mockResolvedValue({ data: {} });
    wrapper = mount(ResetPassword, { global: { plugins } });
    expect(wrapper.findComponent(AuthSplitLayout).exists()).toBe(true);
    await wrapper.get('form').trigger('submit');
    expect(resetPassword).not.toHaveBeenCalled();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      resetPasswordEn.RESET_PASSWORD.EMAIL.ERROR
    );

    await wrapper.get('input').setValue('agent@example.com');
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(resetPassword).toHaveBeenCalledWith({ email: 'agent@example.com' });
    expect(wrapper.get('[role="status"]').text()).toBe(
      resetPasswordEn.RESET_PASSWORD.API.SUCCESS_MESSAGE
    );
  });

  it('translates the attempts limit when asking for the reset link', async () => {
    resetPassword.mockRejectedValue({ response: { status: 429, data: {} } });
    wrapper = mount(ResetPassword, { global: { plugins } });
    await wrapper.get('input').setValue('agent@example.com');
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      login.LOGIN.API.TOO_MANY_REQUESTS
    );
  });

  it('checks both passwords before saving and shows the server error', async () => {
    saveNewPassword.mockRejectedValue(new Error('Token expired'));
    wrapper = mount(PasswordEdit, {
      props: { resetPasswordToken: 'token' },
      global: { plugins },
    });
    expect(wrapper.findComponent(AuthSplitLayout).exists()).toBe(true);
    await wrapper.get('#password').setValue('Secure123!');
    await wrapper.get('#confirm_password').setValue('Secure123');
    await wrapper.get('form').trigger('submit');
    expect(saveNewPassword).not.toHaveBeenCalled();
    expect(wrapper.get('[role="alert"]').text()).toBe(
      setNewPassword.SET_NEW_PASSWORD.CONFIRM_PASSWORD.ERROR
    );

    await wrapper.get('#confirm_password').setValue('Secure123!');
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(saveNewPassword).toHaveBeenCalledWith({
      password: 'Secure123!',
      confirmPassword: 'Secure123!',
      resetPasswordToken: 'token',
    });
    expect(wrapper.get('[role="alert"]').text()).toBe('Token expired');
  });
});
