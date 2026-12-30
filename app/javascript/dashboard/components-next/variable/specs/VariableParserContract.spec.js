import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import WhatsAppTemplateParser from '../../whatsapp/WhatsAppTemplateParser.vue';
import TemplateDataField from '../../whatsapp/send-center/TemplateDataField.vue';
import VariablesAPI from 'dashboard/api/variables';
import catalog from '../../variable-picker/specs/catalog.json';
import en from 'dashboard/i18n/locale/en/variables.json';
import whatsapp from 'dashboard/i18n/locale/en/whatsappTemplates.json';

vi.mock('dashboard/api/variables', () => ({ default: { catalog: vi.fn() } }));
const rect = { top: 0, bottom: 0, left: 0, right: 0, width: 0, height: 0 };
Range.prototype.getClientRects = () => [rect];
Range.prototype.getBoundingClientRect = () => rect;
Element.prototype.scrollIntoView = () => {};
let wrapper;
let account = 88000;
afterEach(() => wrapper?.unmount());

it('reloads and sends exact expressions with a header, URL button and ten body fields', async () => {
  VariablesAPI.catalog.mockResolvedValue({ data: structuredClone(catalog) });
  const body = Object.fromEntries(
    Array.from({ length: 10 }, (_, index) => [
      String(index + 1),
      `Sra. {{  contact.name }} ${index} 👋`,
    ])
  );
  const saved = JSON.parse(
    JSON.stringify({
      header: { 1: '{{ contact.name }}' },
      body,
      buttons: [{ type: 'URL', parameter: '{{contact.identifier}}' }],
    })
  );
  account += 1;
  wrapper = mount(WhatsAppTemplateParser, {
    props: {
      template: {
        name: 'appointment',
        components: [
          { type: 'HEADER', format: 'TEXT', text: 'Hola {{1}}' },
          {
            type: 'BODY',
            text: Array.from(
              { length: 10 },
              (_, index) => `Dato ${index + 1}: {{${index + 1}}}`
            ).join('\n'),
          },
          {
            type: 'BUTTONS',
            buttons: [
              { type: 'URL', text: 'Open', url: 'https://example.com/{{1}}' },
            ],
          },
        ],
      },
      modelValue: saved,
    },
    attachTo: document.body,
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: { ...en, ...whatsapp } },
          missingWarn: false,
          fallbackWarn: false,
        }),
        createStore({
          getters: {
            getCurrentAccountId: () => account,
            getCurrentRole: () => 'agent',
            'inboxes/getInboxById': () => () => null,
          },
        }),
      ],
      directives: { tooltip: () => {} },
    },
  });
  await flushPromises();
  const fields = wrapper.findAllComponents(TemplateDataField);
  expect(fields).toHaveLength(12);
  expect(wrapper.find('[data-template-fields] textarea').exists()).toBe(false);
  const last = fields[10].get('textarea');
  await last.trigger('focus');
  expect(last.attributes('aria-label')).toContain('Data 10');
  expect(fields.map(field => field.props('expression'))).toEqual([
    saved.header['1'],
    ...Object.values(body),
    saved.buttons[0].parameter,
  ]);
  wrapper.vm.sendMessage();
  const payload =
    wrapper.emitted('sendMessage')[0][0].templateParams.processed_params;
  expect(payload.body).toEqual(body);
  expect(payload.header['1']).toBe(saved.header['1']);
  expect(payload.buttons['0'].parameter).toBe(saved.buttons['0'].parameter);
  expect(fields[0].get('textarea').element.value).toBe('Contact name');
});
