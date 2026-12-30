import { mount } from '@vue/test-utils';
import Input from '../Input.vue';
import SearchInput from '../SearchInput.vue';
import MultiselectDropdownItems from 'shared/components/ui/MultiselectDropdownItems.vue';
import LabelDropdown from 'shared/components/ui/label/LabelDropdown.vue';

describe('SearchInput', () => {
  it.each(['ltr', 'rtl'])('reserves icon space in %s', direction => {
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search' },
      attrs: { dir: direction },
    });
    const base = wrapper.getComponent(Input);
    const icon = wrapper.get('.i-lucide-search');
    expect(base.props('type')).toBe('search');
    expect(base.classes()).toContain('[&>input]:ltr:!pl-8');
    expect(base.classes()).toContain('[&>input]:rtl:!pr-8');
    expect(base.classes()).not.toContain('[&>input]:min-h-11');
    expect(icon.classes()).toContain('start-2.5');
    expect(icon.classes()).toContain('group-focus-within:text-n-slate-12');
    expect(icon.attributes('aria-hidden')).toBe('true');
    expect(wrapper.attributes('dir')).toBe(direction);
  });

  it.each(['sm', 'md'])('passes size %s to Input', size => {
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search', size },
    });
    expect(wrapper.getComponent(Input).props('size')).toBe(size);
  });

  it('uses the placeholder as the accessible name unless explicitly supplied', async () => {
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search agents' },
    });
    expect(wrapper.get('input').attributes('aria-label')).toBe('Search agents');
    await wrapper.setProps({ ariaLabel: 'Filter agents by name' });
    expect(wrapper.get('input').attributes('aria-label')).toBe(
      'Filter agents by name'
    );
  });

  it('updates the model in both directions and forwards input events', async () => {
    const onInput = vi.fn();
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search', modelValue: 'initial' },
      attrs: { onInput },
    });
    expect(wrapper.get('input').element.value).toBe('initial');
    await wrapper.get('input').setValue('María');
    expect(wrapper.emitted('update:modelValue')).toEqual([['María']]);
    expect(onInput).toHaveBeenCalledOnce();
    await wrapper.setProps({ modelValue: 'updated' });
    expect(wrapper.get('input').element.value).toBe('updated');
  });

  it('clears without submitting, hides the button and restores input focus', async () => {
    const wrapper = mount(SearchInput, {
      attachTo: document.body,
      props: {
        placeholder: 'Search',
        modelValue: 'query',
        clearable: true,
        'onUpdate:modelValue': value => wrapper.setProps({ modelValue: value }),
      },
    });
    const button = wrapper.get('button');
    expect(button.attributes('type')).toBe('button');
    expect(button.attributes('aria-label')).toBeTruthy();
    expect(wrapper.getComponent(Input).classes()).toContain('[&>input]:!pe-8');
    await button.trigger('click');
    expect(wrapper.emitted('update:modelValue')).toEqual([['']]);
    expect(wrapper.get('input').element.value).toBe('');
    expect(wrapper.find('button').exists()).toBe(false);
    expect(document.activeElement).toBe(wrapper.get('input').element);
    wrapper.unmount();
  });

  it('allows explicitly disabling clearing and hides it when empty', async () => {
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search', modelValue: 'query', clearable: false },
    });
    expect(wrapper.find('button').exists()).toBe(false);
    await wrapper.setProps({ clearable: true, modelValue: '' });
    expect(wrapper.find('button').exists()).toBe(false);
  });

  it('disables the input and clear button together', async () => {
    const wrapper = mount(SearchInput, {
      props: {
        placeholder: 'Search',
        modelValue: 'query',
        clearable: true,
        disabled: true,
      },
    });
    expect(wrapper.get('input').element.disabled).toBe(true);
    expect(wrapper.get('button').element.disabled).toBe(true);
    await wrapper.get('button').trigger('click');
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });

  it('keeps responsive widths on the container', () => {
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search' },
      attrs: { class: 'sm:w-56' },
    });
    expect(wrapper.classes()).toContain('w-full');
    expect(wrapper.classes()).toContain('sm:w-56');
    expect(wrapper.get('input').classes()).not.toContain('sm:w-56');
  });
  it.each(['click', 'Escape'])(
    'clears through the existing input event on %s',
    async action => {
      const onInput = vi.fn();
      const wrapper = mount(SearchInput, {
        props: {
          placeholder: 'Search',
          modelValue: 'query',
          'onUpdate:modelValue': value =>
            wrapper.setProps({ modelValue: value }),
        },
        attrs: { onInput },
      });
      if (action === 'click') await wrapper.get('button').trigger('click');
      else await wrapper.get('input').trigger('keydown', { key: 'Escape' });
      expect(wrapper.emitted('update:modelValue')).toEqual([['']]);
      expect(onInput).toHaveBeenCalledOnce();
      expect(onInput.mock.calls[0][0].target.value).toBe('');
      expect(wrapper.get('input').element.value).toBe('');
      wrapper.unmount();
    }
  );

  it('uses Escape to clear before allowing a surrounding popover to close', async () => {
    const close = vi.fn();
    const wrapper = mount({
      components: { SearchInput },
      data: () => ({ query: 'query' }),
      methods: { close },
      template:
        '<div @keydown.esc="close"><SearchInput v-model="query" placeholder="Search" /></div>',
    });
    await wrapper.get('input').trigger('keydown', { key: 'Escape' });
    expect(close).not.toHaveBeenCalled();
    expect(wrapper.get('input').element.value).toBe('');
    await wrapper.get('input').trigger('keydown', { key: 'Escape' });
    expect(close).toHaveBeenCalledOnce();
    wrapper.unmount();
  });

  it('lets menus close on the first Escape even with a search query', async () => {
    const close = vi.fn();
    const wrapper = mount({
      components: { SearchInput },
      data: () => ({ query: 'contact.name' }),
      methods: { close },
      template:
        '<div @keydown.esc="close"><SearchInput v-model="query" :clear-on-escape="false" placeholder="Search" /></div>',
    });
    await wrapper.get('input').trigger('keydown', { key: 'Escape' });
    expect(close).toHaveBeenCalledOnce();
    expect(wrapper.get('input').element.value).toBe('contact.name');
    wrapper.unmount();
  });

  it('leaves IME composition and disabled fields unchanged on Escape', async () => {
    const wrapper = mount(SearchInput, {
      props: { placeholder: 'Search', modelValue: 'query' },
    });
    await wrapper
      .get('input')
      .trigger('keydown', { key: 'Escape', isComposing: true });
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    await wrapper.setProps({ disabled: true });
    await wrapper.get('input').trigger('keydown', { key: 'Escape' });
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
    wrapper.unmount();
  });
  it.each([
    [
      MultiselectDropdownItems,
      {
        options: [
          { id: 1, name: 'Alpha' },
          { id: 2, name: 'Beta' },
        ],
      },
      'filteredOptions',
    ],
    [
      LabelDropdown,
      { accountLabels: [{ title: 'alpha' }, { title: 'beta' }] },
      'filteredActiveLabels',
    ],
  ])(
    'preserves filtering and clearing in legacy conversation selectors',
    async (component, props, results) => {
      const wrapper = mount(component, {
        props,
        global: {
          stubs: {
            Avatar: true,
            Icon: true,
            EmojiIcon: true,
            NextButton: true,
            LabelDropdownItem: true,
            Hotkey: true,
            WootDropdownMenu: { template: '<div><slot /></div>' },
            WootDropdownItem: { template: '<div><slot /></div>' },
          },
        },
      });
      await wrapper.get('input').setValue('beta');
      expect(wrapper.vm[results]).toHaveLength(1);
      await wrapper.getComponent(SearchInput).get('button').trigger('click');
      expect(wrapper.vm[results]).toHaveLength(2);
      wrapper.unmount();
    }
  );
});
