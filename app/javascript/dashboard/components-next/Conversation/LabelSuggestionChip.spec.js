import { computed, nextTick, reactive } from 'vue';
import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import LabelSuggestionChip from './LabelSuggestionChip.vue';
import Label from 'dashboard/components/ui/Label.vue';
import { useAlert } from 'dashboard/composables';
import en from 'dashboard/i18n/locale/en/settings.json';
import es from 'dashboard/i18n/locale/es/settings.json';

const mocks = vi.hoisted(() => ({
  dispatch: vi.fn(),
  dismiss: vi.fn(),
  isError: { value: false },
}));
const labels = [
  { id: 4, title: 'citas', color: '#1f93ff' },
  { id: 5, title: 'seguimiento', color: '#8e4ec6' },
];
const account = reactive({ settings: { label_suggestion_mode: 'all' } });
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: computed(() => account) }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => computed(() => labels),
  useStore: () => ({
    dispatch: (...args) => mocks.dispatch(...args),
    getters: {
      'conversationLabels/getUIFlags': {
        get isError() {
          return mocks.isError.value;
        },
      },
    },
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/captain/labelSuggestions', () => ({
  default: { dismiss: (...args) => mocks.dismiss(...args) },
}));

const chat = (extra = {}) => ({
  id: 12,
  status: 'open',
  labels: [],
  label_suggestion: { label_id: 4 },
  ...extra,
});
const render = (props, locale = 'es') =>
  mount(LabelSuggestionChip, {
    props,
    global: {
      directives: { tooltip: {} },
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
    },
  });

describe('LabelSuggestionChip', () => {
  beforeEach(() => {
    account.settings.label_suggestion_mode = 'all';
    mocks.dispatch.mockReset().mockResolvedValue();
    mocks.dismiss.mockReset().mockResolvedValue();
    mocks.isError.value = false;
    useAlert.mockReset();
  });

  it('hides an already loaded proposal as soon as the account mode is turned off', async () => {
    const wrapper = render({ chat: chat() });
    expect(wrapper.find('[data-testid="label-suggestion-chip"]').exists()).toBe(
      true
    );

    account.settings.label_suggestion_mode = 'off';
    await nextTick();

    expect(wrapper.find('[data-testid="label-suggestion-chip"]').exists()).toBe(
      false
    );
  });

  it('draws the proposed label with its colour and a dashed line', () => {
    const wrapper = render({ chat: chat() });
    const chip = wrapper.get('[data-testid="label-suggestion-chip"]');
    const drawn = chip.get('[data-testid="label-suggestion-label"]');
    // ✓ and then the name are inside the label; × is the badge outside it.
    expect(drawn.element.firstElementChild.dataset.testid).toBe(
      'label-suggestion-accept'
    );
    expect(drawn.text()).toBe('citas');
    expect(drawn.find('[data-testid="label-suggestion-accept"]').exists()).toBe(
      true
    );
    expect(
      drawn.find('[data-testid="label-suggestion-dismiss"]').exists()
    ).toBe(false);
    expect(drawn.classes()).toEqual(
      expect.arrayContaining(['label', 'dashed'])
    );
    expect(drawn.attributes('style')).toContain('rgba(31, 147, 255');
    expect(chip.attributes('aria-label')).toBe('Etiqueta propuesta: citas');
  });

  it.each([
    ['no proposal', { label_suggestion: null }],
    ['somebody labelled the chat', { labels: ['citas'] }],
    ['the chat was closed', { status: 'resolved' }],
    [
      'the label does not exist any more',
      { label_suggestion: { label_id: 99 } },
    ],
  ])('is not drawn when %s', (_, extra) => {
    expect(
      render({ chat: chat(extra) })
        .find('[data-testid="label-suggestion-chip"]')
        .exists()
    ).toBe(false);
  });

  it('✓ puts the label through the normal labelling path, then retires the proposal', async () => {
    const wrapper = render({ chat: chat() });
    await wrapper
      .get('[data-testid="label-suggestion-accept"]')
      .trigger('click');
    await Promise.resolve();
    expect(mocks.dispatch.mock.calls).toEqual([
      ['conversationLabels/update', { conversationId: 12, labels: ['citas'] }],
      [
        'setLabelSuggestion',
        { id: 12, label_suggestion: null, labels: ['citas'] },
      ],
    ]);
    expect(mocks.dismiss).not.toHaveBeenCalled();
  });

  it('tells the person when the label could not be put', async () => {
    mocks.isError.value = true;
    const wrapper = render({ chat: chat() });
    await wrapper
      .get('[data-testid="label-suggestion-accept"]')
      .trigger('click');
    await Promise.resolve();
    expect(useAlert).toHaveBeenCalledWith(
      'No se pudo poner la etiqueta. Intenta de nuevo.'
    );
    expect(mocks.dispatch).toHaveBeenCalledTimes(1);
    expect(wrapper.find('[data-testid="label-suggestion-chip"]').exists()).toBe(
      true
    );
  });

  it('× dismisses it for the team and removes it from the list', async () => {
    const wrapper = render({ chat: chat() });
    await wrapper
      .get('[data-testid="label-suggestion-dismiss"]')
      .trigger('click');
    await Promise.resolve();
    expect(mocks.dismiss).toHaveBeenCalledWith(12);
    expect(mocks.dispatch).toHaveBeenCalledWith('setLabelSuggestion', {
      id: 12,
      label_suggestion: null,
    });
  });

  it('keeps the proposal and says so when the × fails', async () => {
    mocks.dismiss.mockRejectedValue(new Error('x'));
    const wrapper = render({ chat: chat() });
    await wrapper
      .get('[data-testid="label-suggestion-dismiss"]')
      .trigger('click');
    await Promise.resolve();
    await Promise.resolve();
    expect(mocks.dispatch).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalled();
  });

  it.each([
    ['pane', []],
    ['details', []],
    ['card', ['small']],
  ])('is the same label component as a real one in %s', (size, extra) => {
    const real = mount(Label, {
      props: { title: 'citas', color: '#1f93ff', variant: 'dashed' },
    });
    const drawn = render({ chat: chat(), size }).getComponent(Label);
    expect(drawn.props('variant')).toBe('dashed');
    expect(drawn.props('small')).toBe(size === 'card');
    expect(drawn.classes()).toEqual(
      expect.arrayContaining([...real.classes(), ...extra])
    );
    expect(drawn.attributes('style')).toBe(real.attributes('style'));
    // The name keeps the type size of a real label; the air is balanced around ✓ and name.
    expect(drawn.get('span.truncate').classes()).toEqual(
      expect.arrayContaining(['ps-0', 'pe-1', 'text-sm'])
    );
  });

  it('gives a clickable real label narrow air, not the padding of a button', () => {
    const name = mount(Label, {
      props: { title: 'citas', variant: 'smooth', selectable: true },
    }).get('button');
    expect(name.classes()).toContain('!px-1');
  });

  it('is solid behind only where it floats over the chat', () => {
    const classes = size =>
      render({ chat: chat(), size })
        .get('[data-testid="label-suggestion-chip"]')
        .classes();
    expect(classes('pane')).toEqual(
      expect.arrayContaining(['bg-n-solid-1', 'shadow-md'])
    );
    expect(classes('details')).not.toContain('bg-n-solid-1');
  });

  it('matches the label of the expanded list in its row size', () => {
    const drawn = render({ chat: chat(), size: 'row' }).get(
      '[data-testid="label-suggestion-label"]'
    );
    expect(drawn.classes()).toEqual(
      expect.arrayContaining(['text-xxs', 'rounded-md', 'border-dashed'])
    );
  });

  it('does not open the chat when ✓ or × are clicked', async () => {
    const onOuterClick = vi.fn();
    const wrapper = mount(
      {
        components: { LabelSuggestionChip },
        props: ['chat'],
        template:
          '<div @click="$attrs.onOuter()"><LabelSuggestionChip :chat="chat" /></div>',
      },
      {
        props: { chat: chat(), onOuter: onOuterClick },
        global: {
          directives: { tooltip: {} },
          plugins: [
            createI18n({ legacy: false, locale: 'es', messages: { en, es } }),
          ],
        },
      }
    );
    await wrapper
      .get('[data-testid="label-suggestion-accept"]')
      .trigger('click');
    await wrapper
      .get('[data-testid="label-suggestion-dismiss"]')
      .trigger('click');
    expect(onOuterClick).not.toHaveBeenCalled();
  });

  it('can be used with the keyboard: both are real buttons with a name', () => {
    const wrapper = render({ chat: chat() }, 'en');
    const buttons = wrapper.findAll('button');
    expect(buttons.map(b => b.attributes('aria-label'))).toEqual([
      'Add the label',
      'Dismiss the suggestion',
    ]);
    expect(buttons.every(b => b.attributes('type') === 'button')).toBe(true);
  });
});
