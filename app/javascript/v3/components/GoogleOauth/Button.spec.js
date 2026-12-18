import { mount, flushPromises } from '@vue/test-utils';
import GoogleOAuthButton from './Button.vue';

describe('GoogleOAuthButton', () => {
  afterEach(() => {
    document.head.querySelector('meta[name="csrf-token"]')?.remove();
  });

  it('posts to OmniAuth with the Rails CSRF token and continuation outside state', async () => {
    const meta = document.createElement('meta');
    meta.name = 'csrf-token';
    meta.content = 'rails-csrf-token';
    document.head.appendChild(meta);
    const wrapper = mount(GoogleOAuthButton, {
      props: {
        redirectUrl: 'settings/integrations/shopify',
        ssoAccountId: '42',
        ssoConversationId: '7',
      },
      global: { mocks: { $t: value => value } },
    });
    await flushPromises();
    expect(wrapper.attributes()).toMatchObject({
      method: 'POST',
      action: '/omniauth/google_oauth2',
    });
    expect(wrapper.get('input[name="authenticity_token"]').element.value).toBe(
      'rails-csrf-token'
    );
    expect(wrapper.get('input[name="sso_account_id"]').element.value).toBe(
      '42'
    );
    expect(wrapper.get('input[name="sso_conversation_id"]').element.value).toBe(
      '7'
    );
    expect(wrapper.get('input[name="redirect_url"]').element.value).toBe(
      'settings/integrations/shopify'
    );
    expect(wrapper.find('input[name="state"]').exists()).toBe(false);
    expect(wrapper.get('button').attributes('type')).toBe('submit');
  });

  it('keeps the existing login label and signup slot', () => {
    const wrapper = mount(GoogleOAuthButton, {
      global: { mocks: { $t: value => value } },
    });
    expect(wrapper.get('button').text()).toBe('LOGIN.OAUTH.GOOGLE_LOGIN');
    const signup = mount(GoogleOAuthButton, {
      slots: { default: 'Registrarte con Google' },
    });
    expect(signup.get('button').text()).toBe('Registrarte con Google');
    expect(signup.find('input[name="sso_account_id"]').exists()).toBe(false);
  });
});
