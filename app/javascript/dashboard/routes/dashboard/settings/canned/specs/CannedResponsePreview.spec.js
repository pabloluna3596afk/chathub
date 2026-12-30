import { shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import CannedResponsePreview from '../CannedResponsePreview.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import VariablePreviewWarning from 'dashboard/components-next/variable/VariablePreviewWarning.vue';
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
        {
          name: 'inbox_name',
          key: 'inbox.name',
          reference: { path: 'inbox.name' },
          legacyPaths: [],
          label: 'Bandeja',
        },
      ],
    },
  }),
}));

describe('saved response preview context', () => {
  it('warns about deleted data and previews the empty Liquid output', () => {
    const wrapper = shallowMount(CannedResponsePreview, {
      props: {
        content: 'Antes {{ dato_borrado_g }} después',
        files: [],
        inboxes: [{ id: 1, channel_type: 'Channel::Api' }],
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
    expect(wrapper.vm.preview.content).toBe('Antes  después');
    expect(
      wrapper.findComponent(VariablePreviewWarning).props('expressions')
    ).toEqual(['{{ dato_borrado_g }}']);
    expect(wrapper.text()).not.toContain('Se envía sin cambios');
    wrapper.unmount();
  });
  it('previews each channel once without using a specific inbox context', async () => {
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
    expect(wrapper.vm.previews).toHaveLength(2);
    expect(wrapper.vm.preview.content).toBe(
      'Cuenta real / Camila Torres / Ana / Atención al cliente'
    );
    const content = wrapper.vm.preview.content;
    expect(content).not.toMatch(/account.name|Bandeja Norte|Bandeja Sur/);
    const tabs = wrapper
      .findAllComponents(Button)
      .filter(button => button.attributes('aria-pressed') !== undefined);
    expect(tabs).toHaveLength(2);
    await tabs[1].trigger('click');
    expect(wrapper.vm.preview.inbox.channel_type).toBe('Channel::WebWidget');
    expect(wrapper.vm.preview.content).toBe(content);
    await tabs[0].trigger('click');
    expect(wrapper.vm.preview.inbox.channel_type).toBe('Channel::Api');
    expect(wrapper.vm.preview.content).toBe(content);
    await wrapper.setProps({
      inboxes: [
        { id: 2, name: 'Bandeja Sur', channel_type: 'Channel::Api' },
        { id: 1, name: 'Bandeja Norte', channel_type: 'Channel::Api' },
        { id: 3, name: 'Tienda web', channel_type: 'Channel::WebWidget' },
      ],
    });
    expect(wrapper.vm.preview.content).toBe(content);
    wrapper.unmount();
  });
});
