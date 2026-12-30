import { mount, flushPromises } from '@vue/test-utils';
import { computed, defineComponent, h, ref } from 'vue';
import { useListFilters } from 'dashboard/composables/useListFilters';
import ListToolbar from '../ListToolbar.vue';
import ListNoResults from '../ListNoResults.vue';
import { withFullI18n } from 'test-i18n';

withFullI18n('es');

const viewport = vi.hoisted(() => ({ isMobile: false }));
vi.mock('@vueuse/core', async importOriginal => {
  const { ref: vueRef } = await import('vue');
  return {
    ...(await importOriginal()),
    useMediaQuery: () => vueRef(viewport.isMobile),
  };
});

const RECORDS = [
  { id: 1, name: 'confirmar', category: 'Citas', scope: 'account' },
  { id: 2, name: 'saludo', category: 'Atención', scope: 'account' },
  { id: 3, name: 'horario', category: 'Información', scope: 'account' },
  { id: 4, name: 'ubicacion', category: 'Información', scope: 'mine' },
  { id: 5, name: 'examen', category: '', scope: 'mine' },
];

it('keeps the mobile filter launcher visible when a single filter fits inline', async () => {
  viewport.isMobile = true;
  const client = vi
    .spyOn(HTMLElement.prototype, 'clientWidth', 'get')
    .mockReturnValue(1000);
  const scroll = vi
    .spyOn(HTMLElement.prototype, 'scrollWidth', 'get')
    .mockReturnValue(1000);
  const wrapper = mount(ListToolbar, {
    props: {
      responsiveFilters: true,
      filters: [
        {
          key: 'sort',
          label: 'Ordenar',
          persistent: true,
          value: '',
          options: [{ value: 'name', label: 'Nombre' }],
        },
      ],
    },
  });
  try {
    await flushPromises();
    expect(wrapper.get('[data-testid="list-filters-button"]').isVisible()).toBe(
      true
    );
  } finally {
    wrapper.unmount();
    client.mockRestore();
    scroll.mockRestore();
    viewport.isMobile = false;
  }
});

const List = defineComponent({
  setup() {
    const searchQuery = ref('');
    const scope = ref('all');
    const categories = ref([]);
    const list = useListFilters({
      records: ref(RECORDS),
      searchQuery,
      search: (records, query) =>
        records.filter(record => record.name.includes(query)),
      filters: computed(() => [
        {
          key: 'scope',
          label: 'Visibilidad',
          options: [
            { value: 'all', label: 'Todas' },
            { value: 'account', label: 'Cuenta' },
          ],
          model: scope,
          matches: (record, value) => record.scope === value,
        },
        {
          key: 'category',
          label: 'Categoría',
          multiple: true,
          options: ['Atención', 'Citas', 'Información', ''].map(value => ({
            value,
            label: value || 'Sin categoría',
          })),
          model: categories,
          matches: (record, value) => record.category === value,
        },
      ]),
    });
    return { ...list, searchQuery, scope, categories };
  },
  render() {
    return h('div', [
      h(ListToolbar, {
        searchPlaceholder: 'Buscar respuestas',
        searchLabel: 'Buscar respuestas predefinidas',
        searchQuery: this.searchQuery,
        'onUpdate:searchQuery': value => {
          this.searchQuery = value;
        },
        filters: this.toolbarFilters,
        count: this.filteredRecords.length,
        totalLabel: '5 respuestas',
        onFilterChange: this.setFilter,
        onClear: this.clearFilters,
      }),
      this.filteredRecords.length
        ? h(
            'ul',
            this.filteredRecords.map(({ name }) => h('li', name))
          )
        : h(ListNoResults, {
            query: this.searchQuery,
            hasFilters: this.hasFilters,
            onClear: this.clearFilters,
          }),
    ]);
  },
});

const byTestId = id => document.querySelector(`[data-testid="${id}"]`);
const menu = () => document.querySelector('[data-menu-popover]');
const options = () => [...menu().querySelectorAll('[role^="menuitem"]')];
const option = text =>
  options().find(element => element.textContent.trim().startsWith(text));
const click = async element => {
  element.click();
  await flushPromises();
};
const press = async (element, key) => {
  element.dispatchEvent(
    new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true })
  );
  await flushPromises();
};

describe('ListToolbar', () => {
  let wrapper;
  const render = async () => {
    wrapper = mount(List, {
      attachTo: document.body,
    });
    await flushPromises();
  };
  const rows = () => wrapper.findAll('li').map(row => row.text());
  const count = () => byTestId('list-count').textContent.trim();

  beforeEach(() => {
    viewport.isMobile = false;
  });
  afterEach(() => wrapper.unmount());

  it('says the name of each filter and the plain total while nothing is chosen', async () => {
    await render();
    expect(byTestId('filter-scope').textContent.trim()).toBe('Visibilidad');
    expect(byTestId('filter-category').textContent.trim()).toBe('Categoría');
    expect(count()).toBe('5 respuestas');
    expect(byTestId('list-clear-all')).toBeNull();
    expect(wrapper.get('input').attributes('aria-label')).toBe(
      'Buscar respuestas predefinidas'
    );
    expect(wrapper.get('[role="search"]').exists()).toBe(true);
  });

  it('keeps the menu open while several values are marked and sums them', async () => {
    await render();
    await click(byTestId('filter-category'));
    expect(options().map(item => item.textContent.replace(/\s+/g, ''))).toEqual(
      ['Atención', 'Citas', 'Información', 'Sincategoría']
    );

    await click(option('Citas'));
    await click(option('Atención'));
    expect(menu()).not.toBeNull();
    expect(option('Citas').getAttribute('aria-checked')).toBe('true');
    expect(option('Información').getAttribute('aria-checked')).toBe('false');
    expect(rows()).toEqual(['confirmar', 'saludo']);
    expect(count()).toBe('2 de 5 respuestas');

    const button = byTestId('filter-category');
    expect(button.textContent).toContain('Citas +1');
    expect(button.getAttribute('aria-label')).toBe(
      'Categoría: Citas, Atención'
    );

    await click(option('Quitar selección'));
    expect(rows()).toHaveLength(5);
    expect(menu()).not.toBeNull();
    expect(option('Quitar selección')).toBeUndefined();
  });

  it('counts each option with the other filters applied, not with its own', async () => {
    await render();
    await click(byTestId('filter-scope'));
    await click(option('Cuenta'));
    expect(menu()).toBeNull();
    await click(byTestId('filter-category'));
    await click(option('Citas'));
    expect(option('Información').textContent.trim()).toBe('Información');
    expect(option('Atención').textContent.trim()).toBe('Atención');
    expect(option('Sin categoría').textContent.trim()).toBe('Sin categoría');
    expect(rows()).toEqual(['confirmar']);
  });

  it('removes one filter without opening it and keeps the others', async () => {
    await render();
    wrapper.vm.scope = 'account';
    wrapper.vm.categories = ['Citas'];
    await flushPromises();
    const remove = byTestId('filter-category-remove');
    expect(remove.parentElement.closest('button')).toBeNull();
    expect(remove.getAttribute('aria-label')).toBe(
      'Quitar filtro Categoría: Citas'
    );
    await click(remove);
    expect(menu()).toBeNull();
    expect(wrapper.vm.categories).toEqual([]);
    expect(wrapper.vm.scope).toBe('account');
    expect(document.activeElement).toBe(byTestId('filter-category'));
  });

  it('offers to clear everything when nothing matches and returns to the search', async () => {
    await render();
    wrapper.vm.scope = 'account';
    await wrapper.get('input').setValue('factura');
    await flushPromises();
    expect(count()).toBe('0 de 5 respuestas');
    const message = wrapper.getComponent(ListNoResults);
    expect(message.text()).toContain('Nada coincide con «factura»');
    expect(message.text()).toContain(
      'Prueba con otra palabra o quita un filtro.'
    );
    message.get('button').element.focus();
    await message.get('button').trigger('click');
    await flushPromises();
    expect(rows()).toHaveLength(5);
    expect(wrapper.get('input').element.value).toBe('');
    expect(wrapper.vm.scope).toBe('all');
    expect(document.activeElement).toBe(wrapper.get('input').element);
  });

  it('clears text and filters from the bar', async () => {
    await render();
    wrapper.vm.categories = ['Citas'];
    await wrapper.get('input').setValue('conf');
    await flushPromises();
    await click(byTestId('list-clear-all'));
    expect(rows()).toHaveLength(5);
    expect(byTestId('list-clear-all')).toBeNull();
  });

  it('works with the keyboard alone', async () => {
    await render();
    const trigger = byTestId('filter-category');
    trigger.focus();
    await press(trigger, 'ArrowDown');
    expect(document.activeElement).toBe(option('Atención'));
    await press(document.activeElement, 'ArrowDown');
    expect(document.activeElement).toBe(option('Citas'));
    await press(document.activeElement, 'End');
    expect(document.activeElement).toBe(option('Sin categoría'));
    await press(document.activeElement, 'Home');
    // The browser turns Enter and Space on a button into a click.
    await click(document.activeElement);
    expect(document.activeElement).toBe(option('Atención'));
    await press(document.activeElement, 'Escape');
    expect(menu()).toBeNull();
    expect(wrapper.vm.categories).toEqual(['Atención']);
    expect(document.activeElement).toBe(byTestId('filter-category'));

    await press(document.activeElement, 'Delete');
    expect(wrapper.vm.categories).toEqual([]);

    await click(byTestId('filter-category'));
    await press(document.activeElement, 'Tab');
    expect(menu()).toBeNull();
    expect(document.activeElement).toBe(byTestId('filter-category'));
  });

  it('forgets a choice that no longer exists', async () => {
    await render();
    wrapper.vm.categories = ['Borrada'];
    await flushPromises();
    expect(rows()).toHaveLength(5);
    expect(byTestId('filter-category-remove')).toBeNull();
  });

  describe('on a phone', () => {
    beforeEach(() => {
      viewport.isMobile = true;
    });

    it('groups the filters in one button that counts filters, not values', async () => {
      await render();
      expect(byTestId('filter-scope')).toBeNull();
      const button = byTestId('list-filters-button');
      expect(button.textContent.trim()).toBe('Filtros');
      await click(button);
      await click(option('Cuenta'));
      await click(option('Citas'));
      await click(option('Atención'));
      expect(menu()).not.toBeNull();
      expect(rows()).toEqual(['confirmar', 'saludo']);
      expect(button.textContent).toMatch(/Filtros\s*2/);
      expect(wrapper.text()).toContain('Citas +1');

      await click(byTestId('chip-category-remove'));
      expect(wrapper.vm.categories).toEqual([]);
      expect(rows()).toHaveLength(3);
      const clear = byTestId('list-clear-all');
      expect(clear.textContent.trim()).toBe('Limpiar todo');
      await click(clear);
      expect(rows()).toHaveLength(5);
    });
  });
});

describe('ListToolbar with a long list on a phone', () => {
  it('opens the options in their own list and comes back', async () => {
    viewport.isMobile = true;
    const filters = [
      {
        key: 'category',
        label: 'Categoría',
        multiple: true,
        value: [],
        options: Array.from({ length: 8 }, (_, index) => ({
          value: `c${index}`,
          label: `Opción ${index}`,
        })),
      },
      {
        key: 'sort',
        label: 'Orden',
        persistent: true,
        value: 'asc',
        defaultValue: 'desc',
        options: [
          { value: 'desc', label: 'Nuevas' },
          { value: 'asc', label: 'Antiguas' },
        ],
      },
    ];
    const wrapper = mount(ListToolbar, {
      attachTo: document.body,
      props: { filters, totalLabel: '9 eventos' },
    });
    await flushPromises();
    // The order is not a filter: nothing to count nor to clear.
    expect(byTestId('list-filters-button').textContent.trim()).toBe('Filtros');
    expect(byTestId('list-clear-all')).toBeNull();

    await click(byTestId('list-filters-button'));
    await click(option('Categoría'));
    expect(menu().querySelector('input[type="search"]')).not.toBeNull();
    await click(option('Opción 3'));
    expect(wrapper.emitted('filterChange')).toEqual([['category', ['c3']]]);
    await click(option('Categoría'));
    expect(option('Nuevas')).toBeDefined();
    wrapper.unmount();
  });
});

describe('ListToolbar collapsed desktop filters', () => {
  it('keeps one clear action when desktop filters are grouped', async () => {
    viewport.isMobile = false;
    const wrapper = mount(ListToolbar, {
      props: {
        compactFilters: true,
        filters: [
          {
            key: 'stage',
            label: 'Etapa',
            value: 'new',
            defaultValue: 'all',
            options: [
              { value: 'all', label: 'Todas' },
              { value: 'new', label: 'Nuevo' },
            ],
          },
          {
            key: 'owner',
            label: 'Responsable',
            value: 'all',
            defaultValue: 'all',
            options: [{ value: 'all', label: 'Todos' }],
          },
        ],
      },
      attachTo: document.body,
    });
    try {
      await flushPromises();
      expect(wrapper.findAll('[data-testid="list-clear-all"]')).toHaveLength(1);
    } finally {
      wrapper.unmount();
    }
  });

  it.each([
    [0, 'Filtros', false],
    [1, 'Más filtros', false],
    [0, 'Filtros', true],
    [1, 'Más filtros', true],
  ])(
    'names the group with %i inline filters (%s, progressive %s)',
    async (inline, label, progressive) => {
      viewport.isMobile = false;
      const client = vi
        .spyOn(HTMLElement.prototype, 'clientWidth', 'get')
        .mockReturnValue(100);
      const scroll = vi
        .spyOn(HTMLElement.prototype, 'scrollWidth', 'get')
        .mockImplementation(function scrollWidth() {
          return this.querySelectorAll('[data-testid^="filter-"]').length >
            inline
            ? 200
            : 100;
        });
      const filters = ['stage', 'owner'].map(key => ({
        key,
        label: key,
        value: 'all',
        defaultValue: 'all',
        options: [{ value: 'all', label: 'Todas' }],
      }));
      const wrapper = mount(ListToolbar, {
        props: {
          filters,
          responsiveFilters: progressive,
          preserveInlineFilters: progressive,
        },
        attachTo: document.body,
      });
      try {
        await vi.waitFor(() => {
          expect(wrapper.findAll('[data-testid^="filter-"]')).toHaveLength(
            inline
          );
          expect(
            wrapper
              .findAll('[data-testid="list-filters-button"]')
              .find(button => button.isVisible())
              .text()
              .trim()
          ).toBe(label);
        });
      } finally {
        wrapper.unmount();
        client.mockRestore();
        scroll.mockRestore();
      }
    }
  );
});
