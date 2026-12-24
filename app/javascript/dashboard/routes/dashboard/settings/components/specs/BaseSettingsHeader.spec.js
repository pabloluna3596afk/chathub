import { mount } from '@vue/test-utils';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import BaseSettingsHeader from '../BaseSettingsHeader.vue';

vi.mock('dashboard/components/widgets/BackButton.vue', () => ({
  default: { template: '<button />' },
}));
vi.mock('dashboard/components/CustomBrandPolicyWrapper.vue', () => ({
  default: { template: '<div><slot /></div>' },
}));

describe('BaseSettingsHeader', () => {
  it('sizes direct and linked CTAs without sizing nested menu options', () => {
    const wrapper = mount(BaseSettingsHeader, {
      props: { title: 'Settings' },
      slots: {
        actions: `<button data-cta>Add</button>
          <a><button data-cta>Create</button></a>
          <div><button class="py-2" data-format>CSV</button></div>`,
      },
    });
    const actions = wrapper.get('[class*="ms-auto"]');
    const selectors = actions
      .classes()
      .filter(name => name.endsWith(':!h-auto'))
      .map(name =>
        name
          .slice(1, name.indexOf(']'))
          .replaceAll('_', ' ')
          .replace('&', ':scope')
      );
    const sizedButtons = actions.element.querySelectorAll(selectors.join(','));
    expect([...sizedButtons]).toEqual(
      wrapper.findAll('[data-cta]').map(node => node.element)
    );
    expect(wrapper.get('[data-format]').classes()).toContain('py-2');
  });

  it.each(['Buscar agentes', 'Buscar macros', 'Buscar etiquetas'])(
    'preserves the search model for %s',
    async searchPlaceholder => {
      const wrapper = mount(BaseSettingsHeader, {
        props: { title: 'Settings', searchPlaceholder, searchQuery: 'initial' },
      });
      const search = wrapper.getComponent(SearchInput);
      expect(search.classes()).toContain('w-full');
      expect(search.classes()).toContain('sm:w-56');
      expect(search.props('size')).toBe('sm');
      expect(search.props('clearable')).toBe(false);
      const input = wrapper.get('input[type="search"]');
      expect(input.attributes('aria-label')).toBe(searchPlaceholder);
      expect(input.element.value).toBe('initial');
      await input.setValue('María');
      expect(wrapper.emitted('update:searchQuery')).toEqual([['María']]);
      await input.setValue('');
      expect(wrapper.emitted('update:searchQuery')[1]).toEqual(['']);
      await wrapper.setProps({ searchQuery: 'updated' });
      expect(input.element.value).toBe('updated');
    }
  );

  it('keeps tabs, count and actions alongside search', async () => {
    const onClick = vi.fn();
    const wrapper = mount(BaseSettingsHeader, {
      props: { title: 'Settings', searchPlaceholder: 'Search' },
      slots: {
        tabs: '<button>All</button>',
        count: '<span>12 records</span>',
        actions: {
          template: '<button @click="onClick">Add</button>',
          setup: () => ({ onClick }),
        },
      },
    });
    expect(wrapper.find('input').exists()).toBe(true);
    expect(wrapper.text()).toContain('12 records');
    await wrapper.get('button:last-child').trigger('click');
    expect(onClick).toHaveBeenCalledOnce();
  });

  it('does not add a search field or toolbar when unused', () => {
    const wrapper = mount(BaseSettingsHeader, { props: { title: 'Settings' } });
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.get('h1').text()).toBe('Settings');
  });
});

it('keeps filter, search, count and actions in reading order and clears search', async () => {
  const wrapper = mount(BaseSettingsHeader, {
    props: {
      title: 'Settings',
      searchPlaceholder: 'Search replies',
      searchQuery: 'hello',
      searchClearable: true,
    },
    slots: {
      tabs: '<button data-filter>All categories</button>',
      count: '<span data-count>3 replies</span>',
      actions:
        '<button data-presets>View presets</button><button data-add>Add reply</button>',
    },
    global: { mocks: { $t: key => key } },
  });
  const filter = wrapper.get('[data-filter]').element;
  const search = wrapper.getComponent(SearchInput).element;
  expect(filter.parentElement).toBe(search.parentElement);
  const controls = wrapper.findAll(
    '[data-filter], input, [data-count], [data-presets], [data-add]'
  );
  expect(controls.map(control => control.element.tagName)).toEqual([
    'BUTTON',
    'INPUT',
    'SPAN',
    'BUTTON',
    'BUTTON',
  ]);
  await wrapper
    .get('button[aria-label="DATE_PICKER.CLEAR_BUTTON"]')
    .trigger('click');
  expect(wrapper.emitted('update:searchQuery')).toEqual([['']]);
  wrapper.unmount();
});
