import { shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import CannedResponsePreview from '../CannedResponsePreview.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import canned from 'dashboard/i18n/locale/es/cannedMgmt.json';
import variables from 'dashboard/i18n/locale/es/variables.json';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: { name: 'Cuenta real' } } }),
}));
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({
    bindings: {
      value: [
        {
          name: 'cuenta',
          key: 'account.name',
          reference: { path: 'account.name' },
          legacyPaths: [],
          label: 'Cuenta',
        },
        {
          name: 'nombre',
          key: 'contact.name',
          reference: { path: 'contact.name' },
          legacyPaths: [],
          label: 'Contacto',
        },
        {
          name: 'agente',
          key: 'agent.name',
          reference: { path: 'agent.name' },
          legacyPaths: [],
          label: 'Agente',
        },
      ],
    },
  }),
}));

describe('saved response preview context', () => {
  it('uses account data, labels unknown people, and selects each inbox of the same channel', async () => {
    const wrapper = shallowMount(CannedResponsePreview, {
      props: {
        content:
          '{{ account.name }} / {{ contact.name }} / {{ agent.name }} / {{ inbox.name }}',
        files: [],
        inboxes: [
          { id: 1, name: 'Bandeja Norte', channel_type: 'Channel::Api' },
          { id: 2, name: 'Bandeja Sur', channel_type: 'Channel::Api' },
          { id: 3, name: 'Tienda web', channel_type: 'Channel::WebWidget' },
        ],
      },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'es',
            messages: { es: { ...canned, ...variables } },
          }),
        ],
      },
    });
    const selector = wrapper.findComponent(ComboBox);
    expect(selector.props('options')).toHaveLength(2);
    expect(wrapper.vm.preview.content).toBe(
      'Cuenta real / Nombre del contacto / Nombre del agente / Bandeja Norte'
    );
    selector.vm.$emit('update:modelValue', 2);
    await wrapper.vm.$nextTick();
    expect(wrapper.vm.preview.inbox.id).toBe(2);
    expect(wrapper.vm.preview.content).toContain('Bandeja Sur');
    expect(wrapper.vm.preview.content).not.toMatch(/María|Camila|account.name/);
    const tabs = wrapper
      .findAllComponents(Button)
      .filter(button => button.attributes('aria-pressed') !== undefined);
    expect(tabs).toHaveLength(2);
    await tabs[1].trigger('click');
    expect(wrapper.vm.preview.inbox.id).toBe(3);
    expect(wrapper.findComponent(ComboBox).exists()).toBe(false);
    await tabs[0].trigger('click');
    expect(wrapper.vm.preview.inbox.id).toBe(2);
    expect(wrapper.findComponent(ComboBox).props('options')).toHaveLength(2);
    wrapper.unmount();
  });
});
