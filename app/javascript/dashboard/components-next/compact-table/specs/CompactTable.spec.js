import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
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

  it('opens a row once from the row or from its keyboard button', async () => {
    const wrapper = mountTable({ clickable: true });
    await wrapper.findAll('tbody td')[1].trigger('click');
    await wrapper.findAll('tbody button')[1].trigger('click');
    expect(wrapper.emitted('rowClick')).toEqual([[rows[0]], [rows[1]]]);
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
    await wrapper.get('tbody [aria-haspopup]').trigger('click');
    await flushPromises();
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
