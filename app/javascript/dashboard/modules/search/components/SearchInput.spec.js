import { mount } from '@vue/test-utils';
import { buildEmojiSections } from 'shared/components/emoji/pickerHelper';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/emoji.json';
import es from 'dashboard/i18n/locale/es/emoji.json';
import SearchInput from './SearchInput.vue';

describe('search shortcut', () => {
  it.each(['textarea', 'div'])('keeps / in a focused %s editor', async tag => {
    const wrapper = mount(SearchInput, {
      attachTo: document.body,
      global: { mocks: { $t: key => key } },
    });
    const editor = document.createElement(tag);
    if (tag === 'div') {
      editor.contentEditable = 'true';
      editor.tabIndex = 0;
      Object.defineProperty(editor, 'isContentEditable', { value: true });
    }
    document.body.appendChild(editor);
    editor.focus();
    const event = new KeyboardEvent('keydown', {
      key: '/',
      bubbles: true,
      cancelable: true,
    });
    editor.dispatchEvent(event);
    expect(event.defaultPrevented).toBe(false);
    expect(document.activeElement).toBe(editor);
    editor.remove();
    wrapper.unmount();
  });

  it('focuses search with / outside editable elements', () => {
    const wrapper = mount(SearchInput, {
      attachTo: document.body,
      global: { mocks: { $t: key => key } },
    });
    document.body.dispatchEvent(
      new KeyboardEvent('keydown', {
        key: '/',
        bubbles: true,
        cancelable: true,
      })
    );
    expect(document.activeElement).toBe(wrapper.get('input').element);
    wrapper.unmount();
  });

  it('clears the search with the shared clear button', async () => {
    const wrapper = mount(SearchInput, {
      attachTo: document.body,
      props: { modelValue: 'cita' },
      global: { mocks: { $t: key => key } },
    });
    await wrapper.get('button').trigger('click');
    expect(wrapper.emitted('update:modelValue').at(-1)).toEqual(['']);
    expect(document.activeElement).toBe(wrapper.get('input').element);
    wrapper.unmount();
  });
});

describe('global search events', () => {
  afterEach(() => vi.useRealTimers());

  it('emits one search after rapid typing and clears through Escape', async () => {
    vi.useFakeTimers();
    const wrapper = mount(SearchInput, {
      attachTo: document.body,
      props: {
        modelValue: '',
        'onUpdate:modelValue': value => wrapper.setProps({ modelValue: value }),
      },
    });
    try {
      const input = wrapper.get('input');
      await input.setValue('c');
      await input.setValue('ci');
      await input.setValue('cita');
      expect(wrapper.emitted('search')).toBeUndefined();
      await vi.advanceTimersByTimeAsync(500);
      expect(wrapper.emitted('search')).toEqual([['cita']]);
      await input.trigger('keydown', { key: 'Escape' });
      expect(input.element.value).toBe('');
      expect(document.activeElement).toBe(input.element);
      await vi.advanceTimersByTimeAsync(500);
      expect(wrapper.emitted('search')).toEqual([['cita'], ['']]);
    } finally {
      wrapper.unmount();
    }
  });
});

describe('emoji categories', () => {
  it.each([
    ['es', 'Caras y emociones', 'Banderas', 'Símbolos'],
    ['en', 'Smileys & Emotion', 'Flags', 'Symbols'],
  ])(
    'localizes every category in %s without changing search results',
    (locale, first, last, symbols) => {
      const { t } = createI18n({
        legacy: false,
        locale,
        messages: { en, es },
      }).global;
      const sections = buildEmojiSections('', [], 'Recent', t);
      expect(sections).toHaveLength(9);
      expect(sections[0].name).toBe(first);
      expect(sections.at(-1).name).toBe(last);
      expect(sections[7].name).toBe(symbols);
      expect(
        sections.every(section => !section.name.includes('EMOJI_ICON_PICKER.'))
      ).toBe(true);
      const filtered = buildEmojiSections('smile', [], 'Recent', t);
      expect(filtered.length).toBeGreaterThan(0);
      expect(filtered.flatMap(section => section.emojis)).toEqual(
        buildEmojiSections('smile', [], 'Recent').flatMap(
          section => section.emojis
        )
      );
    }
  );
});
