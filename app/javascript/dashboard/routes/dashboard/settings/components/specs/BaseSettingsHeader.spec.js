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
  it.each(['Buscar agentes', 'Buscar macros', 'Buscar etiquetas'])(
    'preserves the search model for %s',
    async searchPlaceholder => {
      const wrapper = mount(BaseSettingsHeader, {
        props: { title: 'Settings', searchPlaceholder, searchQuery: 'initial' },
      });
      const search = wrapper.getComponent(SearchInput);
      expect(search.props('tall')).toBe(true);
      expect(search.props('clearable')).toBe(true);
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

  it('puts the actions in the title row and everything else in one bar', async () => {
    const onClick = vi.fn();
    const wrapper = mount(BaseSettingsHeader, {
      props: {
        title: 'Settings',
        searchPlaceholder: 'Search',
        totalLabel: '12 records',
      },
      slots: {
        tabs: '<button data-tab>All</button>',
        actions: {
          template: '<button data-add @click="onClick">Add</button>',
          setup: () => ({ onClick }),
        },
      },
    });
    const add = wrapper.get('[data-add]');
    expect(wrapper.get('h1').element.parentElement.contains(add.element)).toBe(
      true
    );
    const bar = wrapper.get('[data-testid="list-toolbar"]');
    expect(bar.element.contains(add.element)).toBe(false);
    expect(bar.find('[data-tab]').exists()).toBe(true);
    expect(bar.get('[role="status"]').text()).toBe('12 records');
    await add.trigger('click');
    expect(onClick).toHaveBeenCalledOnce();
  });

  it('does not add a search field or toolbar when unused', () => {
    const wrapper = mount(BaseSettingsHeader, { props: { title: 'Settings' } });
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.get('h1').text()).toBe('Settings');
  });
});

it('passes on the filters and clears the search by itself', async () => {
  const filters = [
    {
      key: 'status',
      label: 'Status',
      value: 'done',
      options: [
        { value: 'all', label: 'All' },
        { value: 'done', label: 'Done' },
      ],
    },
  ];
  const wrapper = mount(BaseSettingsHeader, {
    props: {
      title: 'Settings',
      searchPlaceholder: 'Search replies',
      searchQuery: 'hello',
      filters,
    },
  });
  await wrapper.get('[data-testid="filter-status-remove"]').trigger('click');
  expect(wrapper.emitted('filterChange')).toEqual([['status', 'all']]);
  await wrapper.get('[data-testid="list-clear-all"]').trigger('click');
  expect(wrapper.emitted('update:searchQuery')).toEqual([['']]);
  expect(wrapper.emitted('clear')).toHaveLength(1);
  wrapper.unmount();
});
