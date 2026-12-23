import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import ContactName from './ContactName.vue';
import Avatar from '../avatar/Avatar.vue';
import en from 'dashboard/i18n/locale/en/contact.json';

describe('contact name and avatar rendering', () => {
  it('does not advertise unused field permissions', () => {
    expect(ContactName.props).not.toHaveProperty('phoneVisible');
    expect(ContactName.props).not.toHaveProperty('emailVisible');
  });
  it('shows the formatted fallback with a small visible original emoji', () => {
    const wrapper = mount(ContactName, {
      props: { contact: { id: 9, name: '👩🏽‍⚕️', phoneNumber: '+593987001122' } },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', messages: { en } }),
        ],
      },
    });
    expect(wrapper.text()).toContain('+593 98 700 1122');
    expect(wrapper.text()).toContain('· 👩🏽‍⚕️');
  });

  it('localizes the ID fallback when identifying fields are absent', () => {
    const wrapper = mount(ContactName, {
      props: {
        contact: {
          id: 9,
          name: '.',
        },
      },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'es',
            messages: {
              es: { FILTER: { CONTACT_FALLBACK: 'Contacto #{id}' } },
            },
          }),
        ],
      },
    });
    expect(wrapper.text()).toBe('Contacto #9');
    expect(wrapper.text()).not.toContain('ana@example.test');
    expect(wrapper.text()).not.toContain('593');
  });

  it.each(['.', '...', '\u3164', '\u200b', '-'])(
    'renders a person for %s',
    name => {
      const wrapper = mount(Avatar, { props: { name } });
      expect(wrapper.find('.i-lucide-user').exists()).toBe(true);
    }
  );

  it('renders the whole emoji and prioritizes a real photo', async () => {
    const wrapper = mount(Avatar, { props: { name: '👩🏽‍⚕️' } });
    expect(wrapper.text()).toBe('👩🏽‍⚕️');
    await wrapper.setProps({ src: '/avatar.png' });
    expect(wrapper.find('img').attributes('src')).toBe('/avatar.png');
    expect(wrapper.text()).toBe('');
    await wrapper.find('img').trigger('error');
    expect(wrapper.text()).toBe('👩🏽‍⚕️');
  });

  it.each([
    ['Ana 🌸', 'A'],
    ['李', '李'],
    ['محمد', 'م'],
    ['7', '7'],
  ])('keeps initials for meaningful name %s', (name, initial) => {
    const wrapper = mount(Avatar, { props: { name } });
    expect(wrapper.text()).toBe(initial);
  });
});
