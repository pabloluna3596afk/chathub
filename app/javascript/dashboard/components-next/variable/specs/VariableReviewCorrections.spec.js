import { computed, ref } from 'vue';
import { config, flushPromises, mount, shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { createStore } from 'vuex';
import ContentTemplatesModal from 'dashboard/components/widgets/conversation/ContentTemplates/ContentTemplatesModal.vue';
import MessagePreviewCard from 'dashboard/components-next/Campaigns/WhatsAppCampaign/MessagePreviewCard.vue';
import ContentTemplateParser from '../../content-templates/ContentTemplateParser.vue';
import ContentTemplateForm from '../../NewConversation/components/ContentTemplateForm.vue';
import VariablePreviewDiagnostics from '../VariablePreviewDiagnostics.vue';
import EditableBody from '../../whatsapp/send-center/EditableBody.vue';
import VariablePreviewWarning from '../VariablePreviewWarning.vue';
import {
  unknownVariablesIn,
  withoutUnknownVariables,
} from '../variablePreview';
import VariablesAPI from 'dashboard/api/variables';
import en from 'dashboard/i18n/locale/en/variables.json';

vi.mock(
  'dashboard/components-next/whatsapp/send-center/useSystemVariables',
  () => ({
    useSystemVariables: () => ({ options: ref([]), status: ref('ready') }),
  })
);

config.global.stubs.ChatPreview = { template: '<div><slot /></div>' };
vi.mock('dashboard/components-next/popover/Popover.vue', () => ({
  default: { methods: { show() {}, hide() {} }, template: '<span />' },
}));

vi.mock('dashboard/api/variables', () => ({ default: { preview: vi.fn() } }));
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({
    status: ref('ready'),
    bindings: computed(() => [
      {
        expression: '{{ contact.name }}',
        reference: { path: 'contact.name' },
        key: 'contact.name',
        label: 'Contact name',
        legacyPaths: ['contact.full_name'],
      },
    ]),
  }),
}));

const template = {
  friendly_name: 'appointment',
  body: 'Hola {{1}}.',
  language: 'es',
};
let wrapper;
afterEach(() => wrapper?.unmount());

it('identifies removed data without confusing known paths or their aliases', () => {
  const bindings = [
    { expression: '{{ contact.name }}', legacyPaths: ['contact.full_name'] },
  ];
  expect(
    unknownVariablesIn(
      ['{{contact.name}} {{ contact.full_name }} {{ deleted }}'],
      bindings
    )
  ).toEqual(['{{ deleted }}']);
  expect(
    withoutUnknownVariables('Antes {{deleted}} después', ['{{ deleted }}'])
  ).toBe('Antes  después');
});

it('preserves literal code as the protected Liquid content renderer does', () => {
  const text = 'Antes {{ deleted }} y `{{ deleted }}` después';
  const unknown = unknownVariablesIn([text], [], true);
  expect(withoutUnknownVariables(text, unknown, true)).toBe(
    'Antes  y `{{ deleted }}` después'
  );
  expect(unknownVariablesIn(['`{{ deleted }}`'], [], true)).toEqual([]);
});

it('does not diagnose Liquid literals or filtered expressions as deleted catalog data', () => {
  const text =
    '{{2}} {{ true }} {{ contact.name | upcase }} {{ deleted | default: "respaldo" }}';
  expect(unknownVariablesIn([text], [])).toEqual([]);
  expect(withoutUnknownVariables(text, unknownVariablesIn([text], []))).toBe(
    text
  );
});

it('forwards the legacy modal conversation context to its shared Twilio parser', async () => {
  const conversation = {
    id: 122,
    meta: { sender: { id: 18, name: 'Marcela' } },
  };
  wrapper = shallowMount(ContentTemplatesModal, {
    props: { show: true, inboxId: 12 },
    global: {
      plugins: [
        createStore({
          getters: {
            getSelectedChat: () => conversation,
            getCurrentUser: () => ({ id: 1 }),
          },
        }),
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
      stubs: {
        'woot-modal': { template: '<div><slot /></div>' },
        'woot-modal-header': true,
      },
    },
  });
  wrapper.vm.selectedContentTemplate = template;
  await flushPromises();
  expect(
    wrapper.findComponent(ContentTemplateParser).props('resolveContext')
  ).toEqual({
    contact: conversation.meta.sender,
    conversation,
    agent: { id: 1 },
  });
  expect(wrapper.findComponent(ContentTemplateParser).props('inboxId')).toBe(
    12
  );
});

it('uses the conversation resolution for Twilio and sends the exact expression', async () => {
  VariablesAPI.preview.mockResolvedValue({
    data: { results: [[{ status: 'value', value: 'Marcela Ribadeneira' }]] },
  });
  wrapper = shallowMount(ContentTemplateParser, {
    props: {
      template,
      inboxId: 12,
      resolveContext: { conversation: { id: 122 } },
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
    },
  });
  wrapper.vm.processedParams['1'] = '{{  contact.name }}';
  await flushPromises();
  expect(VariablesAPI.preview).toHaveBeenLastCalledWith(
    {
      surface: 'message',
      contexts: [{ conversation_id: 122, inbox_id: 12 }],
      texts: ['{{  contact.name }}'],
    },
    expect.any(AbortSignal)
  );
  expect(wrapper.findComponent(EditableBody).props('values')).toEqual({
    1: 'Marcela Ribadeneira',
  });
  wrapper.vm.sendMessage();
  expect(
    wrapper.emitted('sendMessage')[0][0].templateParams.processed_params
  ).toEqual({ 1: '{{  contact.name }}' });
});

it('uses the selected contact, and a label when composing without a contact', async () => {
  VariablesAPI.preview.mockResolvedValue({
    data: { results: [[{ status: 'value', value: 'Marcela' }]] },
  });
  wrapper = shallowMount(ContentTemplateParser, {
    props: { template, resolveContext: { contact: { id: 23 } } },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
    },
  });
  wrapper.vm.processedParams['1'] = '{{ contact.name }}';
  await flushPromises();
  expect(VariablesAPI.preview.mock.calls.at(-1)[0].contexts).toEqual([
    { contact_id: 23 },
  ]);
  expect(wrapper.findComponent(EditableBody).props('values')['1']).toBe(
    'Marcela'
  );
  await wrapper.setProps({ resolveContext: {} });
  await flushPromises();
  expect(wrapper.findComponent(EditableBody).props('values')['1']).toBe(
    'Contact name'
  );
});

it('forwards a newly selected contact through the new conversation form', async () => {
  wrapper = shallowMount(ContentTemplateForm, {
    props: { template, contact: { id: 23 }, inboxId: 12 },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
    },
  });
  expect(
    wrapper.findComponent(ContentTemplateParser).props('resolveContext')
  ).toEqual({ contact: { id: 23 } });
  await wrapper.setProps({ contact: { id: 24 } });
  expect(
    wrapper.findComponent(ContentTemplateParser).props('resolveContext')
  ).toEqual({ contact: { id: 24 } });
});

it('shows an amber diagnostic even after the server has removed the deleted value', () => {
  wrapper = mount(VariablePreviewDiagnostics, {
    props: {
      texts: ['{{ deleted }}'],
    },
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
    },
  });
  expect(wrapper.get('[data-variable-preview-warning]').classes()).toContain(
    'text-n-amber-12'
  );
  expect(wrapper.text()).toContain(
    'This data no longer exists: it is sent as empty text.'
  );
  expect(wrapper.text()).not.toContain('{{ deleted }}');
  expect(wrapper.text()).not.toContain('…');
});

it('states the literal-code behavior of Google invitations', () => {
  wrapper = mount(VariablePreviewWarning, {
    props: { expressions: ['{{ deleted }}'], outcome: 'code' },
    global: {
      plugins: [createI18n({ legacy: false, locale: 'en', messages: { en } })],
    },
  });
  expect(wrapper.text()).toContain('the customer will see the code');
});

it('warns about campaign exclusions even when no eligible contact can be previewed', () => {
  wrapper = mount(MessagePreviewCard, {
    props: {
      template: {
        name: 'appointment',
        components: [{ type: 'BODY', text: 'Hola {{1}}' }],
      },
      sourceParams: { body: { 1: '{{ deleted }}' } },
      contact: null,
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
    },
  });
  expect(wrapper.get('[data-variable-preview-warning]').text()).toContain(
    'contacts missing it will not receive the campaign'
  );
  expect(wrapper.find('[data-campaign-preview-bubble]').exists()).toBe(true);
  expect(wrapper.get('[data-variable-preview-warning]').text()).toContain(
    'no longer exists'
  );
});

it('explains the strict Captain template delivery outcome', () => {
  wrapper = mount(VariablePreviewDiagnostics, {
    props: {
      texts: ['{{ deleted }}'],
      surface: 'captain',
      outcome: 'template',
    },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
    },
  });
  expect(wrapper.get('[data-variable-preview-warning]').text()).toContain(
    'this template will not be sent until you fix it'
  );
  expect(wrapper.text()).not.toContain('{{ deleted }}');
});
