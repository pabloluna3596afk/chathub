import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import MessagePreviewCard from '../MessagePreviewCard.vue';
import { withFullI18n } from 'test-i18n';
withFullI18n('en');
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({ bindings: ref([]), status: ref('ready') }),
}));
vi.mock(
  'dashboard/components-next/whatsapp/send-center/useSystemVariables',
  () => ({
    useSystemVariables: () => ({ options: ref([]), status: ref('ready') }),
  })
);
vi.mock('dashboard/components-next/popover/Popover.vue', () => ({
  default: { methods: { show() {}, hide() {} }, template: '<span />' },
}));

it('edits header, body and link in the campaign bubble without changing per-contact expressions', async () => {
  const template = {
    name: 'appointment',
    components: [
      { type: 'HEADER', format: 'TEXT', text: 'Reminder {{1}}' },
      { type: 'BODY', text: 'Hello {{1}}, your appointment is {{2}}.' },
      {
        type: 'BUTTONS',
        buttons: [
          { type: 'URL', text: 'Open', url: 'https://example.com/{{1}}' },
        ],
      },
    ],
  };
  const sourceParams = {
    header: { 1: '{{ contact.name }}' },
    body: { 1: '{{ contact.name }}', 2: '30/12/2026' },
    buttons: [{ type: 'url', parameter: 'path' }],
  };
  const original = JSON.stringify(sourceParams);
  const wrapper = mount(MessagePreviewCard, {
    props: {
      template,
      sourceTemplate: template,
      contact: { name: 'Camila Torres' },
      sourceParams,
      processedParams: {
        header: { 1: 'Camila' },
        body: { 1: 'Camila', 2: '30/12/2026' },
      },
    },
    global: { stubs: { FormattedContent: true, AttachmentChips: true } },
  });
  try {
    await flushPromises();
    const fields = wrapper.findAll('textarea');
    expect(fields.map(field => field.element.value)).toEqual([
      'Camila',
      'Camila',
      '30/12/2026',
      'path',
    ]);
    await fields[2].setValue('31/12/2026');

    expect(wrapper.emitted('update:sourceParams').at(-1)[0]).toEqual({
      ...sourceParams,
      body: { ...sourceParams.body, 2: '31/12/2026' },
    });
    await fields[3].setValue('new-path');
    expect(wrapper.emitted('update:sourceParams').at(-1)[0].buttons).toEqual([
      { type: 'url', parameter: 'new-path' },
    ]);
    expect(JSON.stringify(sourceParams)).toBe(original);
  } finally {
    wrapper.unmount();
  }
});
