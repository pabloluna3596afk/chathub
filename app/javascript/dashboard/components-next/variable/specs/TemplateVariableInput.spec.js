import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import TemplateVariableInput from '../TemplateVariableInput.vue';
import WhatsAppTemplateParser from '../../whatsapp/WhatsAppTemplateParser.vue';
import ContentTemplateParser from '../../content-templates/ContentTemplateParser.vue';
import TemplateDataField from '../../whatsapp/send-center/TemplateDataField.vue';
import VariablesAPI from 'dashboard/api/variables';
import catalog from '../../variable-picker/specs/catalog.json';
import en from 'dashboard/i18n/locale/en/variables.json';
import es from 'dashboard/i18n/locale/es/variables.json';

vi.mock('dashboard/api/variables', () => ({
  default: { catalog: vi.fn(), preview: vi.fn() },
}));
let wrapper;
let account = 5000;
beforeEach(() => {
  account += 1;
  VariablesAPI.catalog.mockResolvedValue({ data: structuredClone(catalog) });
});
afterEach(() => wrapper?.unmount());

it.each([
  [
    WhatsAppTemplateParser,
    {
      name: 'test',
      components: [
        { type: 'HEADER', format: 'TEXT', text: '{{title}}' },
        { type: 'BODY', text: '{{1}} / {{2}}' },
      ],
    },
    3,
  ],
  [ContentTemplateParser, { friendly_name: 'test', body: '{{1}} / {{2}}' }, 2],
])(
  'edits each field through the shared parser editor for %s',
  async (parser, template, count) => {
    wrapper = mount(parser, {
      props: { template },
      attachTo: document.body,
      global: {
        stubs: { Teleport: true },
        directives: { tooltip: () => {} },
        plugins: [
          createI18n({ legacy: false, locale: 'es', messages: { en, es } }),
          createStore({
            getters: {
              getCurrentAccountId: () => account,
              getCurrentRole: () => 'agent',
              'inboxes/getInboxById': () => () => null,
            },
          }),
        ],
      },
    });
    await flushPromises();
    expect(wrapper.findAllComponents(TemplateVariableInput)).toHaveLength(0);
    const fields = wrapper.findAllComponents(TemplateDataField);
    expect(fields).toHaveLength(count);
    const offset = parser === WhatsAppTemplateParser ? 1 : 0;
    if (offset) await fields[0].get('textarea').setValue('Cita');
    fields[offset].vm.$emit('select', '{{ contact.name }}');
    await flushPromises();
    const params =
      parser === WhatsAppTemplateParser
        ? wrapper.vm.processedParams.body
        : wrapper.vm.processedParams;
    expect(params['1']).toBe('{{ contact.name }}');
    await fields[offset].get('textarea').setValue('Ana');
    await fields[offset + 1].get('textarea').setValue('Martes');
    wrapper.vm.sendMessage();
    const saved =
      wrapper.emitted('sendMessage')[0][0].templateParams.processed_params;
    expect(offset ? saved.body : saved).toEqual({ 1: 'Ana', 2: 'Martes' });
    if (offset) expect(saved.header).toEqual({ title: 'Cita' });
  }
);
