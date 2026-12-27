import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import LabelSuggestionsDialog from './LabelSuggestionsDialog.vue';
import en from 'dashboard/i18n/locale/en/settings.json';
import es from 'dashboard/i18n/locale/es/settings.json';

const Dialog = {
  props: ['title', 'description', 'confirmButtonLabel'],
  emits: ['confirm'],
  setup(_, { expose }) {
    expose({ open: () => {}, close: () => {} });
  },
  template:
    '<div><h2>{{ title }}</h2><p>{{ description }}</p><slot /><button data-testid="confirm" @click="$emit(\'confirm\')">{{ confirmButtonLabel }}</button></div>',
};
const RadioCard = {
  props: ['id', 'label', 'description', 'isActive', 'disabled'],
  emits: ['select'],
  template:
    '<button :id="id" :data-active="isActive" :disabled="disabled" @click="$emit(\'select\', id)">{{ label }}: {{ description }}</button>',
};
const TITLES = { 1: 'citas', 2: 'seguimiento', 3: 'otra' };
const label = (id, status, tenths) => ({
  label_id: id,
  title: TITLES[id],
  status,
  tenths,
});
const render = (panel, locale = 'es') =>
  mount(LabelSuggestionsDialog, {
    props: { panel },
    global: {
      stubs: { Dialog, RadioCard },
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
    },
  });

describe('LabelSuggestionsDialog', () => {
  it('warns that it is still learning and that nothing is sent to the customer', () => {
    const wrapper = render({ mode: 'off', overall_tenths: 7, labels: [] });
    expect(wrapper.text()).toContain('Activar sugerencias de etiquetas');
    expect(wrapper.text()).toContain(
      'Tu equipo siempre confirma cada etiqueta'
    );
    expect(wrapper.text()).toContain('no se envía nada al cliente');
  });

  it('offers the ready labels by name, preselected, and says how often "all" is wrong', () => {
    const wrapper = render({
      mode: 'off',
      overall_tenths: 7,
      labels: [
        label(1, 'ready', 9),
        label(2, 'ready', 8),
        label(3, 'studying', 5),
      ],
    });
    expect(wrapper.get('#label-suggestions-ready').text()).toContain(
      '2 etiquetas: citas y seguimiento.'
    );
    expect(
      wrapper.get('#label-suggestions-ready').attributes('data-active')
    ).toBe('true');
    expect(wrapper.get('#label-suggestions-all').text()).toContain(
      'Hoy se equivoca en 3 de cada 10.'
    );
  });

  it('disables "only ready" when none is ready and starts on "all"', () => {
    const wrapper = render({
      mode: 'off',
      overall_tenths: null,
      labels: [label(3, 'studying', 5)],
    });
    expect(
      wrapper.get('#label-suggestions-ready').attributes('disabled')
    ).toBeDefined();
    expect(wrapper.get('#label-suggestions-all').text()).toContain(
      'Aún no se sabe cuánto se equivoca.'
    );
  });

  it('emits the chosen mode', async () => {
    const wrapper = render({
      mode: 'off',
      overall_tenths: 7,
      labels: [label(1, 'ready', 9)],
    });
    wrapper.vm.open();
    await wrapper.get('#label-suggestions-all').trigger('click');
    await wrapper.get('[data-testid="confirm"]').trigger('click');
    expect(wrapper.emitted('confirm')[0]).toEqual(['all']);
  });

  it('is changeable once active', () => {
    const wrapper = render(
      { mode: 'all', overall_tenths: 7, labels: [] },
      'en'
    );
    expect(wrapper.text()).toContain('Change label suggestions');
    expect(
      wrapper.get('#label-suggestions-all').attributes('data-active')
    ).toBe('true');
  });
});
