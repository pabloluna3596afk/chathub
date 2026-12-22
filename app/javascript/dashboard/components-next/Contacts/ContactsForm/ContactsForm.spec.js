import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import ContactsForm from './ContactsForm.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import en from 'dashboard/i18n/locale/en/contact.json';
import es from 'dashboard/i18n/locale/es/contact.json';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: ref({ id: 1 }),
    isCloudFeatureEnabled: () => false,
  }),
}));

describe('contact form feedback and localization', () => {
  it('names creation correctly, explains invalid email and offers localized country search terms', async () => {
    const wrapper = mount(ContactsForm, {
      props: { isNewContact: true },
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'es', messages: { en, es } }),
        ],
        stubs: {
          ComboBox: true,
          PhoneNumberInput: true,
          CompanySelector: true,
        },
      },
    });
    expect(wrapper.text()).toContain('Añadir contacto');
    const email = wrapper.find(
      'input[placeholder="Introduce la dirección de correo electrónico"]'
    );
    const emailInput = email.exists() ? email : wrapper.findAll('input')[2];
    await emailInput.setValue('invalid');
    await emailInput.trigger('blur');
    await flushPromises();
    expect(wrapper.text()).toContain('Introduce un correo válido.');
    expect(emailInput.attributes('aria-invalid')).toBe('true');
    expect(emailInput.attributes('aria-describedby')).toBeTruthy();
    expect(
      wrapper
        .findComponent(ComboBox)
        .props('options')
        .find(country => country.value === 'US')
    ).toEqual({
      value: 'US',
      label: 'Estados Unidos',
      searchTerms: ['United States'],
    });
    wrapper.unmount();
  });
});
