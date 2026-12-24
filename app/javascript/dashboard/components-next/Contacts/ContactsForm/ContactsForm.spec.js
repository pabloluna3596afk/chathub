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
  it.each([
    ['phoneNumber', '+593987001122'],
    ['email', 'ana@example.test'],
    ['documentNumber', 'D-1234'],
  ])(
    'requires name and an identifying field when creating with %s',
    async (field, value) => {
      const wrapper = mount(ContactsForm, {
        props: { isNewContact: true },
        global: {
          stubs: {
            ComboBox: true,
            PhoneNumberInput: true,
            CompanySelector: true,
          },
        },
      });
      wrapper.vm.state.firstName = 'Ana';
      wrapper.vm.state.name = 'Ana';
      await flushPromises();
      expect(wrapper.vm.isFormInvalid).toBe(true);
      wrapper.vm.state.additionalAttributes.socialProfiles.telegram = '@ana';
      await flushPromises();
      expect(wrapper.vm.isFormInvalid).toBe(true);
      wrapper.vm.state[field] = value;
      await flushPromises();
      expect(wrapper.vm.isFormInvalid).toBe(false);
      wrapper.unmount();
    }
  );

  it.each(['phoneNumber', 'email', 'documentNumber'])(
    'does not count nonbreaking whitespace in %s as identifying data',
    async field => {
      const wrapper = mount(ContactsForm, {
        props: { isNewContact: true },
        global: {
          stubs: {
            ComboBox: true,
            PhoneNumberInput: true,
            CompanySelector: true,
          },
        },
      });
      wrapper.vm.state.firstName = 'Ana';
      wrapper.vm.state.name = 'Ana';
      wrapper.vm.state[field] = '\u00a0';
      await flushPromises();
      expect(wrapper.vm.isFormInvalid).toBe(true);
      wrapper.unmount();
    }
  );

  it('does not require identifying fields for an existing contact and keeps the raw emoji name', async () => {
    const wrapper = mount(ContactsForm, {
      props: {
        contactData: {
          id: 9,
          name: '🌸',
          email: '',
          phoneNumber: '',
          documentNumber: '',
        },
      },
      global: {
        stubs: {
          ComboBox: true,
          PhoneNumberInput: true,
          CompanySelector: true,
        },
      },
    });
    await flushPromises();
    expect(wrapper.vm.state.name).toBe('🌸');
    expect(wrapper.vm.isFormInvalid).toBe(false);
    wrapper.unmount();
  });

  it('does not count a hidden document field as identifying data', async () => {
    const wrapper = mount(ContactsForm, {
      props: { isNewContact: true, hideDocumentNumber: true },
      global: {
        stubs: {
          ComboBox: true,
          PhoneNumberInput: true,
          CompanySelector: true,
        },
      },
    });
    wrapper.vm.state.firstName = 'Ana';
    wrapper.vm.state.name = 'Ana';
    wrapper.vm.state.documentNumber = 'D-1234';
    await flushPromises();
    expect(wrapper.vm.isFormInvalid).toBe(true);
    wrapper.unmount();
  });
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
    expect(wrapper.text()).toContain(
      'Agrega un teléfono, correo o documento para encontrarlo después'
    );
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
    await wrapper.setProps({ hideDocumentNumber: true });
    expect(wrapper.text()).toContain(
      'Agrega un teléfono o correo para encontrarlo después'
    );
    expect(
      wrapper
        .findAll('input')
        .some(
          input =>
            input.attributes('placeholder') ===
            es.CONTACTS_LAYOUT.CARD.EDIT_DETAILS_FORM.FORM.DOCUMENT_NUMBER
              .PLACEHOLDER
        )
    ).toBe(false);
    wrapper.unmount();
  });
});
