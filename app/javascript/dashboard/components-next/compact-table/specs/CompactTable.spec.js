import { mount, flushPromises } from '@vue/test-utils';
import { h, reactive, ref } from 'vue';
import CompactTable from '../CompactTable.vue';
import CompactTableSubtitle from '../CompactTableSubtitle.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

const viewport = vi.hoisted(() => ({ isMobile: false }));
vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useBreakpoints: () => ({ smaller: () => ref(viewport.isMobile) }),
}));

const columns = [
  { key: 'name', label: 'Name', sortKey: 'name' },
  { key: 'email', label: 'Email' },
  { key: 'total', label: 'Total', numeric: true, sortKey: 'total' },
];
const rows = [
  { id: 1, name: 'Ana', email: 'ana@test.co', total: 0 },
  { id: 2, name: 'Luis', email: '', total: 12 },
];

const mountTable = (props = {}, slots = {}) =>
  mount(CompactTable, {
    attachTo: document.body,
    props: { label: 'People', columns, rows, ...props },
    slots,
  });

describe('CompactTable', () => {
  it('does not leave a separator before the first available identifying value', () => {
    const wrapper = mount(CompactTableSubtitle, {
      props: {
        columns: [{ key: 'person' }, { key: 'email' }],
        row: { person: '', email: 'agenda@local.test' },
      },
    });
    expect(wrapper.text()).toBe('agenda@local.test');
    wrapper.unmount();
  });

  it('reuses unchanged cells while sorting and still observes row and external slot updates', async () => {
    const records = reactive(rows.map(row => ({ ...row })));
    const prefix = ref('Before');
    const email = vi.fn(({ row }) =>
      h('span', `${prefix.value}: ${row.email}`)
    );
    const wrapper = mountTable(
      { localSort: true, rows: records },
      { 'cell-email': email }
    );
    const cells = wrapper.findAll('tbody td').map(cell => cell.element);
    const initialCalls = email.mock.calls.length;
    await wrapper.get('thead button').trigger('click');
    await wrapper.get('thead button').trigger('click');
    expect(email).toHaveBeenCalledTimes(initialCalls);
    expect(
      wrapper.findAll('tbody td').every(cell => cells.includes(cell.element))
    ).toBe(true);
    records[0].email = 'changed@test.co';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Before: changed@test.co');
    prefix.value = 'After';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('After: changed@test.co');
    await wrapper.setProps({ selectable: true, selectedIds: [1] });
    expect(
      wrapper
        .findAll('tbody tr')
        .find(row => row.attributes('data-row-key') === '1')
        .attributes('aria-selected')
    ).toBe('true');
    wrapper.unmount();
  });

  it('keeps action definitions while reordering and updates reactive disabled permissions', async () => {
    const busy = ref(null);
    const actions = vi.fn(row => [
      { action: 'edit', label: 'Edit', disabled: busy.value === row.id },
    ]);
    const wrapper = mountTable({ localSort: true, rowActions: actions });
    const initialCalls = actions.mock.calls.length;
    await wrapper.get('thead button').trigger('click');
    await wrapper.get('thead button').trigger('click');
    expect(actions).toHaveBeenCalledTimes(initialCalls);
    busy.value = 1;
    await wrapper.vm.$nextTick();
    const first = wrapper
      .findAll('tbody tr')
      .find(row => row.attributes('data-row-key') === '1');
    expect(first.get('button[aria-label="Edit"]').element.disabled).toBe(true);
    busy.value = null;
    await wrapper.vm.$nextTick();
    expect(first.get('button[aria-label="Edit"]').element.disabled).toBe(false);
    wrapper.unmount();
  });

  it('shows the value used for sorting a card and restores its usual metadata on the third click', async () => {
    viewport.isMobile = true;
    const wrapper = mountTable(
      { localSort: true },
      {
        meta: 'Usual metadata',
        'cell-total':
          '<template #default="{ row }">Total: {{ row.total }}</template>',
      }
    );
    const sort = wrapper.findAll('[role="group"] button')[1];
    await sort.trigger('click');
    expect(wrapper.findAll('[data-compact-card]')[0].text()).toContain(
      'Total: 0'
    );
    expect(wrapper.findAll('[data-compact-card]')[0].text()).not.toContain(
      'Usual metadata'
    );
    await sort.trigger('click');
    await sort.trigger('click');
    expect(wrapper.findAll('[data-compact-card]')[0].text()).toContain(
      'Usual metadata'
    );
    wrapper.unmount();
  });

  it('sorts complete lists by value, keeps blanks last and restores their original order', async () => {
    const original = [
      { id: 1, name: 'Zulu', total: 10 },
      { id: 2, name: 'Álvaro', total: 2 },
      { id: 3, name: '', total: null },
      { id: 4, name: 'alvaro', total: 0 },
    ];
    const wrapper = mountTable({ localSort: true, rows: original });
    const header = wrapper.get('thead button');
    await header.trigger('click');
    expect(
      wrapper.findAll('tbody tr').map(row => row.findAll('td')[0].text())
    ).toEqual(['Álvaro', 'alvaro', 'Zulu', '']);
    expect(wrapper.get('th').attributes('aria-sort')).toBe('ascending');
    await header.trigger('click');
    expect(
      wrapper.findAll('tbody tr').map(row => row.findAll('td')[0].text())
    ).toEqual(['Zulu', 'Álvaro', 'alvaro', '']);
    await header.trigger('click');
    expect(wrapper.get('th').attributes('aria-sort')).toBe('none');
    expect(
      wrapper.findAll('tbody tr').map(row => row.findAll('td')[0].text())
    ).toEqual(['Zulu', 'Álvaro', '', 'alvaro']);
    await wrapper.findAll('thead button')[1].trigger('click');
    expect(
      wrapper.findAll('tbody tr').map(row => row.findAll('td')[2].text())
    ).toEqual(['0', '2', '10', 'GENERAL.TABLE.NO_DATA']);
    await wrapper.findAll('thead button')[1].trigger('click');
    expect(
      wrapper.findAll('tbody tr').map(row => row.findAll('td')[2].text())
    ).toEqual(['10', '2', '0', 'GENERAL.TABLE.NO_DATA']);
    expect(original.map(row => row.id)).toEqual([1, 2, 3, 4]);
    expect(wrapper.emitted('update:sort')).toBeUndefined();
    wrapper.unmount();
  });

  it('uses raw date values and keeps local sorting available on cards', async () => {
    viewport.isMobile = true;
    const wrapper = mountTable({
      localSort: true,
      columns: [
        {
          key: 'name',
          label: 'Date',
          sortKey: 'date',
          sortValue: row => row.createdAt,
        },
      ],
      rows: [
        { id: 1, name: '1 Jan', createdAt: 200 },
        { id: 2, name: '31 Dec', createdAt: 100 },
      ],
    });
    await wrapper.get('[role="group"] button').trigger('click');
    expect(
      wrapper.findAll('[data-compact-card]').map(card => card.text())
    ).toEqual(['31 Dec', '1 Jan']);
    await wrapper.setProps({
      rows: [
        { id: 1, name: '1 Jan', createdAt: 200 },
        { id: 2, name: '31 Dec', createdAt: 100 },
        { id: 3, name: '30 Dec', createdAt: 50 },
      ],
    });
    expect(
      wrapper.findAll('[data-compact-card]').map(card => card.text())
    ).toEqual(['30 Dec', '31 Dec', '1 Jan']);
    wrapper.unmount();
  });

  it('renders group headings and keeps completion separate from opening a row', async () => {
    const wrapper = mountTable(
      {
        clickable: true,
        groupBy: row => (row.id === 1 ? 'Today' : 'Upcoming'),
      },
      {
        group: '<template #default="{ group }">{{ group }}</template>',
        'leading-action':
          '<button type="button" aria-label="Complete" @click.stop />',
      }
    );
    expect(wrapper.text()).toContain('Today');
    expect(wrapper.text()).toContain('Upcoming');
    await wrapper.get('button[aria-label="Complete"]').trigger('click');
    expect(wrapper.emitted('rowClick')).toBeUndefined();
    expect(wrapper.findAll('tbody tr')).toHaveLength(4);
    wrapper.unmount();
  });

  beforeEach(() => {
    viewport.isMobile = false;
  });

  it('uses the existing cards when its container cannot fit a desktop table', async () => {
    const wrapper = mountTable({ stacked: true });
    expect(wrapper.find('table').exists()).toBe(false);
    expect(wrapper.findAll('[data-compact-card]')).toHaveLength(2);
    await wrapper.setProps({ stacked: false });
    expect(wrapper.find('table').exists()).toBe(true);
    wrapper.unmount();
  });

  it('names the table, keeps zero and marks missing values', () => {
    const wrapper = mountTable();
    expect(wrapper.get('table').attributes('aria-label')).toBe('People');
    const cells = wrapper.findAll('tbody td').map(cell => cell.text());
    expect(cells).toEqual([
      'Ana',
      'ana@test.co',
      '0',
      'Luis',
      wrapper.vm.$t('GENERAL.TABLE.NO_DATA'),
      '12',
    ]);
    expect(wrapper.find('tbody .sr-only').exists()).toBe(true);
    expect(wrapper.find('tbody button').exists()).toBe(false);
    wrapper.unmount();
  });

  it('opens a space of its own under a row from a real button', async () => {
    const wrapper = mountTable(
      { expandable: true, expandedIds: [2], expandLabel: 'Notes' },
      {
        expanded: ({ row }) =>
          h('p', { 'data-extra': row.id }, `Extra ${row.name}`),
      }
    );
    const buttons = wrapper.findAll('tbody button[aria-expanded]');
    expect(buttons.map(button => button.attributes('aria-expanded'))).toEqual([
      'false',
      'true',
    ]);
    expect(buttons[0].attributes('aria-label')).toBe('Notes');
    expect(wrapper.findAll('[data-extra]')).toHaveLength(1);
    expect(wrapper.get('[data-extra]').text()).toBe('Extra Luis');
    // One cell under every column, plus the one for the button.
    expect(wrapper.get('[data-extra]').element.closest('td').colSpan).toBe(4);
    await buttons[0].trigger('click');
    expect(wrapper.emitted('toggleExpand')[0][0]).toMatchObject({ id: 1 });
    expect(wrapper.emitted('rowClick')).toBeUndefined();
    wrapper.unmount();
  });

  it('also opens an expandable row from the row, but not from its links', async () => {
    const wrapper = mountTable(
      { expandable: true, expandLabel: 'Notes' },
      {
        'cell-email': ({ row }) =>
          h('a', { href: '#', class: 'link' }, row.name),
      }
    );
    await wrapper.findAll('tbody tr')[0].trigger('click');
    expect(wrapper.emitted('toggleExpand')).toHaveLength(1);
    await wrapper.get('tbody a.link').trigger('click');
    expect(wrapper.emitted('toggleExpand')).toHaveLength(1);
    wrapper.unmount();
  });

  it('explains a column from its header with the table tooltip', () => {
    const wrapper = mountTable({
      columns: [{ ...columns[0], help: 'The name' }, columns[1], columns[2]],
    });
    expect(wrapper.get('thead [data-tip]').attributes('data-tip')).toBe(
      'The name'
    );
    wrapper.unmount();
  });

  it('opens a row once from the row or from its keyboard button', async () => {
    const wrapper = mountTable({ clickable: true });
    await wrapper.findAll('tbody td')[1].trigger('click');
    await wrapper.findAll('tbody button')[1].trigger('click');
    expect(wrapper.emitted('rowClick')).toEqual([[rows[0]], [rows[1]]]);
    const row = wrapper.get('tbody tr');
    expect(row.attributes('tabindex')).toBe('0');
    await row.trigger('keydown', { key: 'Enter' });
    expect(wrapper.emitted('rowClick')).toEqual([
      [rows[0]],
      [rows[1]],
      [rows[0]],
    ]);
    await row.get('button').trigger('keydown', { key: 'Enter' });
    expect(wrapper.emitted('rowClick')).toHaveLength(3);
    wrapper.unmount();
  });

  it('announces the order and flips it on the active column', async () => {
    const wrapper = mountTable({ activeSort: 'name', activeOrdering: '' });
    const heads = wrapper.findAll('thead th');
    expect(heads.map(head => head.attributes('aria-sort'))).toEqual([
      'ascending',
      undefined,
      'none',
    ]);
    await heads[0].get('button').trigger('click');
    await heads[2].get('button').trigger('click');
    expect(wrapper.emitted('update:sort')).toEqual([
      [{ sort: 'name', order: '-' }],
      [{ sort: 'total', order: '' }],
    ]);
    wrapper.unmount();
  });

  it('selects one or every row without opening it', async () => {
    const wrapper = mountTable({
      clickable: true,
      selectable: true,
      selectedIds: [1],
      selectLabel: row => `Select ${row.name}`,
    });
    const boxes = wrapper.findAll('input[type="checkbox"]');
    expect(boxes[0].element.indeterminate).toBe(true);
    expect(boxes[1].attributes('aria-label')).toBe('Select Ana');
    await boxes[2].trigger('click');
    await boxes[0].trigger('click');
    expect(wrapper.emitted('toggleRow')[0]).toEqual([{ id: 2, value: true }]);
    expect(wrapper.emitted('toggleAll')[0]).toEqual([true]);
    expect(wrapper.emitted('rowClick')).toBeUndefined();
    wrapper.unmount();
  });

  it('mounts the menu of a row only when used, with delete apart and last', async () => {
    const wrapper = mountTable({
      clickable: true,
      rowActions: row =>
        row.id === 1
          ? [
              { action: 'delete', label: 'Delete' },
              { action: 'edit', label: 'Edit' },
              { action: 'duplicate', label: 'Duplicate' },
              { action: 'export', label: 'Export' },
            ]
          : [],
    });
    expect(wrapper.findAll('tbody [aria-haspopup]')).toHaveLength(1);
    expect(
      wrapper.get('tbody [aria-haspopup]').attributes('aria-label')
    ).toContain('Ana');
    await wrapper.get('tbody [aria-haspopup]').trigger('click');
    await flushPromises();
    expect(
      wrapper.get('tbody [aria-haspopup]').attributes('data-tip')
    ).toBeUndefined();
    const items = wrapper.getComponent(DropdownMenu).findAll('button');
    expect(items.map(item => item.text())).toEqual([
      'Edit',
      'Duplicate',
      'Export',
      'Delete',
    ]);
    expect(items[3].classes()).toContain('!text-n-ruby-11');
    await items[3].trigger('click');
    await flushPromises();
    expect(wrapper.emitted('action')).toEqual([
      [{ row: rows[0], action: 'delete' }],
    ]);
    expect(document.activeElement).toBe(
      wrapper.get('tbody [aria-haspopup]').element
    );
    expect(wrapper.emitted('rowClick')).toBeUndefined();
    expect(
      wrapper.get('tbody [aria-haspopup]').attributes('aria-label')
    ).toContain('Ana');
    wrapper.unmount();
  });

  it('keeps the header while loading and shows the empty message after', async () => {
    const wrapper = mountTable({
      rows: [],
      isLoading: true,
      emptyMessage: 'Nobody yet',
    });
    expect(wrapper.findAll('thead th')).toHaveLength(3);
    expect(wrapper.findAll('[data-loading-row]')).toHaveLength(8);
    expect(wrapper.get('table').attributes('aria-busy')).toBe('true');
    await wrapper.setProps({ isLoading: false });
    expect(wrapper.find('table').exists()).toBe(false);
    expect(wrapper.text()).toContain('Nobody yet');
    wrapper.unmount();
  });

  it('draws one card per row on mobile', async () => {
    viewport.isMobile = true;
    const wrapper = mountTable({ clickable: true }, { meta: 'details' });
    expect(wrapper.find('table').exists()).toBe(false);
    const cards = wrapper.findAll('[data-compact-card]');
    expect(cards.map(card => card.text())).toEqual([
      'Anadetails',
      'Luisdetails',
    ]);
    await cards[1].get('button').trigger('click');
    expect(wrapper.emitted('rowClick')).toEqual([[rows[1]]]);
    wrapper.unmount();
  });
});
