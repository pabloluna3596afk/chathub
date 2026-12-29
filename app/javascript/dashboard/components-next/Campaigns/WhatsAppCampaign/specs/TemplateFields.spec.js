import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import TemplateFields from '../TemplateFields.vue';
import WhatsAppTemplateParser from 'dashboard/components-next/whatsapp/WhatsAppTemplateParser.vue';
import TemplateVariableInput from 'dashboard/components-next/variable/TemplateVariableInput.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Input from 'dashboard/components-next/input/Input.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, values) =>
      values ? `${key} ${Object.values(values).join(' ')}` : key,
  }),
}));
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({
    defaultValues: ref({ nombre: '{{ contact.name }}' }),
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(() => ({ provider: 'whatsapp_cloud' })),
}));

const template = {
  id: 1,
  name: 'greeting',
  language: 'es',
  variable_bindings: { correo: 'contact.email' },
  components: [
    { type: 'HEADER', format: 'TEXT', text: '{{nombre}}' },
    { type: 'BODY', text: '{{correo}} {{fixed}}' },
    {
      type: 'BUTTONS',
      buttons: [
        { type: 'QUICK_REPLY', text: 'Yes' },
        { type: 'URL', text: 'Open', url: 'https://example.com/{{1}}' },
      ],
    },
  ],
};
const global = {
  mocks: {
    $t: (key, values) =>
      values ? `${key} ${Object.values(values).join(' ')}` : key,
  },
  stubs: {
    ComboBox: true,
    TemplateVariableInput: true,
    Input: true,
    NextButton: true,
  },
};

describe('campaign template fields', () => {
  it('restores campaign variables and saved bindings, labels every variable and clears another template', async () => {
    const wrapper = mount(TemplateFields, {
      props: { templates: [template], templateId: 1, inboxId: 4 },
      global,
    });
    await flushPromises();
    const parser = wrapper.getComponent(WhatsAppTemplateParser);
    expect(parser.props('variableSurface')).toBe('campaign');
    expect(parser.props('mediaInboxId')).toBe(4);
    expect(wrapper.get('[data-template-preview]').text()).toBe('');
    expect(parser.vm.processedParams.header.nombre).toBe('{{ contact.name }}');
    expect(parser.vm.processedParams.body.correo).toBe('{{ contact.email }}');
    const fields = wrapper.findAllComponents(TemplateVariableInput);
    expect(fields.every(field => field.props('surface') === 'campaign')).toBe(
      true
    );
    expect(
      wrapper
        .findAll('label')
        .filter(label => !label.classes().includes('sr-only'))
        .map(label => label.attributes('for'))
    ).toEqual([
      'campaign-header-nombre',
      'campaign-body-correo',
      'campaign-body-fixed',
    ]);
    fields[1].vm.$emit('select', { expression: '{{ contact.phone }}' });
    expect(parser.vm.processedParams.body.correo).toContain(
      '{{ contact.phone }}'
    );
    wrapper.getComponent(ComboBox).vm.$emit('update:modelValue', 2);
    expect(wrapper.emitted('update:processedParams').at(-1)).toEqual([{}]);
    wrapper.unmount();
  });

  it.each(['IMAGE', 'DOCUMENT', 'VIDEO'])(
    'keeps saved %s media, static values and sparse button indexes after reopening',
    async format => {
      const mediaTemplate = {
        ...template,
        components: [
          { type: 'HEADER', format },
          ...template.components.slice(1),
        ],
      };
      const header = {
        media_url: 'https://example.com/file',
        media_name: 'Saved file',
        media_type: format.toLowerCase(),
        media_id: 'meta-id',
        media_blob: 'blob-id',
      };
      const saved = {
        header,
        body: { fixed: 'Fixed value', correo: '{{ contact.email }}' },
        buttons: [null, { type: 'url', parameter: 'saved-path' }],
      };
      const wrapper = mount(TemplateFields, {
        props: {
          templates: [mediaTemplate],
          templateId: 1,
          processedParams: saved,
          inboxId: 4,
        },
        global,
      });
      await flushPromises();
      const parser = wrapper.getComponent(WhatsAppTemplateParser);
      expect(parser.vm.processedParams.header).toMatchObject(header);
      expect(parser.vm.processedParams.body.fixed).toBe('Fixed value');
      expect(
        wrapper
          .findAll('label')
          .filter(label => !label.classes().includes('sr-only'))
          .map(label => label.attributes('for'))
      ).toEqual(['campaign-body-correo', 'campaign-body-fixed']);
      expect(parser.vm.processedParams.buttons[1].parameter).toBe('saved-path');
      expect(
        wrapper
          .findAllComponents(Input)
          .some(input => input.props('modelValue') === 'saved-path')
      ).toBe(true);
      expect(wrapper.find('[data-testid="template-media-url"]').exists()).toBe(
        false
      );
      if (format === 'DOCUMENT') {
        expect(
          wrapper.find('input[id^=template-document-name]').element.value
        ).toBe('Saved file');
      } else {
        expect(wrapper.text()).not.toContain('Saved file');
      }
      expect(JSON.stringify(parser.vm.processedParams.header)).toBe(
        JSON.stringify(header)
      );
      parser.vm.removeUploadedMedia();
      await flushPromises();
      expect(parser.vm.processedParams.header.media_id).toBeUndefined();
      expect(parser.vm.processedParams.header.media_url).toBe('');
      wrapper.unmount();
    }
  );
});
