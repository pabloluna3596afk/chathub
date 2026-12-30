import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import { Selection } from '@chatwoot/prosemirror-schema';
import TemplateVariableInput from '../TemplateVariableInput.vue';
import VariablePicker from '../../variable-picker/VariablePicker.vue';
import VariablesAPI from 'dashboard/api/variables';
import catalog from '../../variable-picker/specs/catalog.json';
import en from 'dashboard/i18n/locale/en/variables.json';
import es from 'dashboard/i18n/locale/es/variables.json';

vi.mock('dashboard/api/variables', () => ({ default: { catalog: vi.fn() } }));
let editorView;
vi.mock('@chatwoot/prosemirror-schema', async importOriginal => {
  const actual = await importOriginal();
  return {
    ...actual,
    EditorView: class extends actual.EditorView {
      constructor(...args) {
        super(...args);
        editorView = this;
      }
    },
  };
});
const rect = { top: 0, bottom: 0, left: 0, right: 0, width: 0, height: 0 };
Range.prototype.getClientRects = () => [rect];
Range.prototype.getBoundingClientRect = () => rect;
Element.prototype.scrollIntoView = () => {};
let wrapper;
let account = 99000;
beforeEach(() => {
  VariablesAPI.catalog.mockResolvedValue({ data: structuredClone(catalog) });
});
afterEach(() => wrapper?.unmount());

const render = async props => {
  account += 1;
  wrapper = mount(TemplateVariableInput, {
    props: { label: 'Customer', ...props },
    attachTo: document.body,
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en, es },
          missingWarn: false,
          fallbackWarn: false,
        }),
        createStore({
          getters: {
            getCurrentAccountId: () => account,
            getCurrentRole: () => 'agent',
          },
        }),
      ],
      directives: { tooltip: () => {} },
      stubs: { Teleport: true },
    },
  });
  await flushPromises();
  return editorView;
};

it('opens saved data as accessible chips and preserves it when editing around them', async () => {
  const raw = 'Sra. {{  contact.name }} 👋';
  const view = await render({ modelValue: raw });
  expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  expect(wrapper.get('[data-variable-chip]').attributes('aria-label')).toBe(
    'data Contact name'
  );
  view.dispatch(view.state.tr.insertText('Hola ', 1));
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toBe(`Hola ${raw}`);
  wrapper
    .getComponent(VariablePicker)
    .vm.$emit('select', { expression: '{{ contact.email }}' });
  await flushPromises();
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toContain(
    '{{ contact.email }}'
  );
});

it('copies exact expressions, removes an atom and undoes the removal', async () => {
  const raw = 'Hola {{ contact.name }}';
  const view = await render({ modelValue: raw });
  const slice = view.state.doc.slice(1, view.state.doc.content.size - 1);
  expect(view.props.clipboardTextSerializer(slice)).toBe(raw);
  await wrapper.get('[data-variable-chip] button').trigger('click');
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toBe('Hola ');
  await wrapper
    .get('[contenteditable]')
    .trigger('keydown', { key: 'z', keyCode: 90, ctrlKey: true });
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toBe(raw);
});

it('converts pasted expressions, keeps unknown data, and preserves multiline text', async () => {
  const view = await render({ multiline: true });
  const raw = 'Hola {{ contact.name }}\n\n{{dato_borrado}} 👩🏽‍💻';
  view.props.handlePaste(view, { clipboardData: { getData: () => raw } });
  await flushPromises();
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toBe(raw);
  expect(wrapper.findAll('[data-variable-chip]')).toHaveLength(2);
  expect(wrapper.text()).toContain('This data no longer exists');
  expect(wrapper.get('[data-variable-chip]').find('button').exists()).toBe(
    false
  );
});

it('inserts at the cursor and enforces the raw text limit', async () => {
  const view = await render({ modelValue: 'Antes después', maxLength: 50 });
  view.dispatch(
    view.state.tr.setSelection(Selection.near(view.state.doc.resolve(7)))
  );
  wrapper.vm.insertVariable('{{ contact.name }}');
  expect(wrapper.emitted('update:modelValue').at(-1)[0]).toBe(
    'Antes {{ contact.name }}después'
  );
  wrapper.vm.insertVariable('x'.repeat(100));
  expect(wrapper.emitted('update:modelValue')).toHaveLength(1);
});

it('keeps labels human during catalog loading and never emits a display label', async () => {
  let finish;
  VariablesAPI.catalog.mockReturnValue(
    new Promise(resolve => {
      finish = resolve;
    })
  );
  const raw = 'Hola {{ contact.name }}, {{ atributo_999 }}.';
  await render({ modelValue: raw, multiline: true });
  expect(wrapper.text()).toContain('Contact name');
  expect(wrapper.text()).toContain('Loading data');
  expect(wrapper.text()).not.toContain('contact.name');
  expect(wrapper.text()).not.toContain('atributo_999');
  expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  finish({ data: structuredClone(catalog) });
  await flushPromises();
  expect(wrapper.text()).not.toContain('Loading data');
  expect(wrapper.text()).toContain('Contact name');
  expect(wrapper.text()).toContain('This data no longer exists');
  expect(wrapper.emitted('update:modelValue')).toBeUndefined();
});
