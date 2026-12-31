import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import { useRoute } from 'vue-router';
import ListTable from '../ListTable.vue';
import CompactTable from '../CompactTable.vue';
import ListToolbar from 'dashboard/components-next/list-toolbar/ListToolbar.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import { initialTableState } from '../useListTable';

const viewport = vi.hoisted(() => ({ mobile: false }));
vi.mock('@vueuse/core', async importOriginal => {
  const actual = await importOriginal();
  const { ref: vueRef } = await import('vue');
  return {
    ...actual,
    useMediaQuery: query =>
      query === '(max-width: 767px)'
        ? vueRef(viewport.mobile)
        : actual.useMediaQuery(query),
  };
});

vi.mock('vue-router', async () => {
  const { reactive } = await import('vue');
  const route = reactive({ path: '/accounts/1/agents' });
  return { useRoute: () => route };
});

const columns = [
  { key: 'name', label: 'Name', sortKey: 'name' },
  {
    key: 'status',
    label: 'Status',
    sortKey: 'status',
    filter: {
      options: [
        { value: 'open', label: 'Open' },
        { value: 'closed', label: 'Closed' },
      ],
    },
  },
];
const rows = Array.from({ length: 60 }, (_, index) => ({
  id: index + 1,
  name: `Person ${String(60 - index).padStart(2, '0')}`,
  status: index % 2 ? 'open' : 'closed',
}));
const mountList = (props = {}, slots = {}) =>
  mount(ListTable, {
    props: { columns, rows, label: 'People', ...props },
    slots,
  });

beforeEach(() => {
  viewport.mobile = false;
  useRoute().path = '/accounts/1/agents';
  sessionStorage.clear();
});

it('offers mobile sorting even when a short table still fits in columns', async () => {
  viewport.mobile = true;
  const wrapper = mountList({ columns: [columns[0]], rows: rows.slice(0, 2) });
  await wrapper.vm.$nextTick();
  const toolbar = wrapper.getComponent(ListToolbar);
  expect(toolbar.props('filters').map(filter => filter.key)).toContain(
    'list-table-sort'
  );
  expect(wrapper.find('thead').exists()).toBe(true);
  await toolbar.vm.$emit('filterChange', 'list-table-sort', '-name');
  expect(wrapper.getComponent(CompactTable).props('activeOrdering')).toBe('-');
  wrapper.unmount();
});

describe('ListTable', () => {
  it('clears a controlled query and every filter atomically while retaining the sort', async () => {
    const onState = vi.fn();
    const selectedState = ref({
      ...initialTableState(),
      query: 'Person 05',
      filters: { status: ['open'] },
      sort: 'name',
      order: '-',
    });
    const wrapper = mount({
      components: { ListTable },
      setup: () => ({ selectedState, columns, rows, onState }),
      template:
        '<ListTable v-model:state="selectedState" :columns="columns" :rows="rows" label="People" @update:state="onState" />',
    });
    await wrapper.get('[data-testid="list-clear-all"]').trigger('click');
    expect(onState).toHaveBeenCalledTimes(1);
    await wrapper.vm.$nextTick();
    expect(selectedState.value).toEqual({
      ...initialTableState(),
      sort: 'name',
      order: '-',
    });
    expect(wrapper.getComponent(PaginationFooter).props('totalItems')).toBe(60);
    wrapper.unmount();
  });

  it('keeps each page state isolated while the router leaves a mounted list', async () => {
    const agents = mountList();
    agents
      .getComponent(ListToolbar)
      .vm.$emit('update:searchQuery', 'Person 01');
    await agents.vm.$nextTick();
    useRoute().path = '/accounts/1/panels';
    await agents.vm.$nextTick();
    expect(agents.getComponent(ListToolbar).props('searchQuery')).toBe(
      'Person 01'
    );
    const panels = mountList();
    expect(panels.getComponent(ListToolbar).props('searchQuery')).toBe('');
    agents.unmount();
    panels.unmount();
  });

  it('sorts and filters the complete collection before pagination, returning to page one', async () => {
    const wrapper = mountList();
    const footer = wrapper.getComponent(PaginationFooter);
    footer.vm.$emit('update:currentPage', 2);
    await wrapper.vm.$nextTick();
    expect(footer.props('currentPage')).toBe(2);
    const table = wrapper.getComponent(CompactTable);
    table.vm.$emit('update:sort', { sort: 'name', order: '' });
    await wrapper.vm.$nextTick();
    expect(footer.props('currentPage')).toBe(1);
    expect(table.props('rows')[0].name).toBe('Person 01');
    expect(table.props('rows')).toHaveLength(25);
    footer.vm.$emit('update:currentPage', 2);
    await wrapper.vm.$nextTick();
    wrapper
      .getComponent(ListToolbar)
      .vm.$emit('filterChange', 'status', ['open']);
    await wrapper.vm.$nextTick();
    expect(footer.props('currentPage')).toBe(1);
    expect(footer.props('totalItems')).toBe(30);
    expect(table.props('rows').every(row => row.status === 'open')).toBe(true);
    wrapper
      .getComponent(ListToolbar)
      .vm.$emit('filterChange', 'status', ['open', 'closed']);
    await wrapper.vm.$nextTick();
    expect(footer.props('totalItems')).toBe(60);
    wrapper.unmount();
  });

  it('restores search, filters, sort and page after opening a record and returning', async () => {
    const wrapper = mountList();
    wrapper
      .getComponent(CompactTable)
      .vm.$emit('update:sort', { sort: 'name', order: '-' });
    wrapper
      .getComponent(ListToolbar)
      .vm.$emit('filterChange', 'status', ['open']);
    await wrapper.vm.$nextTick();
    wrapper.getComponent(PaginationFooter).vm.$emit('update:currentPage', 2);
    await wrapper.vm.$nextTick();
    wrapper.unmount();
    const restored = mountList();
    expect(restored.getComponent(PaginationFooter).props('currentPage')).toBe(
      2
    );
    expect(restored.getComponent(CompactTable).props('activeSort')).toBe(
      'name'
    );
    expect(
      restored.getComponent(ListToolbar).props('filters')[0].value
    ).toEqual(['open']);
    restored
      .getComponent(ListToolbar)
      .vm.$emit('update:searchQuery', 'Person 01');
    await restored.vm.$nextTick();
    expect(restored.getComponent(PaginationFooter).props('currentPage')).toBe(
      1
    );
    expect(restored.getComponent(PaginationFooter).props('totalItems')).toBe(1);
    restored.unmount();
  });

  it('leaves server records in server order and emits the complete query state', async () => {
    const wrapper = mountList({
      serverSide: true,
      total: 600,
      rows: rows.slice(0, 25),
    });
    wrapper
      .getComponent(CompactTable)
      .vm.$emit('update:sort', { sort: 'name', order: '' });
    await wrapper.vm.$nextTick();
    expect(wrapper.getComponent(CompactTable).props('rows')[0].id).toBe(1);
    expect(wrapper.getComponent(PaginationFooter).props('totalItems')).toBe(
      600
    );
    expect(wrapper.emitted('change').at(-1)[0]).toMatchObject({
      sort: 'name',
      page: 1,
    });
    await wrapper.setProps({ serverSide: false, remoteSort: true, rows });
    wrapper
      .getComponent(ListToolbar)
      .vm.$emit('filterChange', 'status', ['open']);
    await wrapper.vm.$nextTick();
    expect(wrapper.getComponent(CompactTable).props('rows')[0].id).toBe(2);
    expect(wrapper.emitted('update:sort')).toHaveLength(1);
    wrapper.unmount();
  });

  it('hides categorical filters with a single value in the account, independently of search', async () => {
    const wrapper = mountList({
      rows: rows.filter(row => row.status === 'open'),
    });
    expect(wrapper.getComponent(ListToolbar).props('filters')).toEqual([]);
    await wrapper.setProps({ rows });
    expect(wrapper.getComponent(ListToolbar).props('filters')).toHaveLength(1);
    wrapper
      .getComponent(ListToolbar)
      .vm.$emit('update:searchQuery', 'Person 01');
    await wrapper.vm.$nextTick();
    expect(wrapper.getComponent(ListToolbar).props('filters')).toHaveLength(1);
    wrapper.unmount();
  });

  it('preserves scoped slots and row events without forwarding the toolbar into cells', async () => {
    const onRowClick = vi.fn();
    const wrapper = mountList(
      { clickable: true, onRowClick },
      {
        toolbar: '<button data-extra>Extra</button>',
        title:
          '<template #default="{ row }"><strong>{{ row.name }}</strong></template>',
      }
    );
    expect(wrapper.findAll('[data-extra]')).toHaveLength(1);
    await wrapper.get('tbody tr').trigger('click');
    expect(onRowClick).toHaveBeenCalledWith(rows[0]);
    expect(wrapper.get('tbody strong').text()).toBe('Person 60');
    wrapper.unmount();
  });

  it('preserves the three-step local header order and the sorted value on cards', async () => {
    const wrapper = mountList();
    const header = wrapper.get('thead button');
    await header.trigger('click');
    expect(wrapper.getComponent(CompactTable).props('activeOrdering')).toBe('');
    await header.trigger('click');
    expect(wrapper.getComponent(CompactTable).props('activeOrdering')).toBe(
      '-'
    );
    await header.trigger('click');
    expect(wrapper.getComponent(CompactTable).props('activeSort')).toBe('');
    wrapper.unmount();
    const cards = mountList({ stacked: true }, { meta: 'Usual metadata' });
    cards
      .getComponent(CompactTable)
      .vm.$emit('update:sort', { sort: 'status', order: '' });
    await cards.vm.$nextTick();
    expect(cards.get('[data-compact-card]').text()).toContain('closed');
    expect(cards.get('[data-compact-card]').text()).not.toContain(
      'Usual metadata'
    );
    cards.unmount();
  });

  it('keeps the toolbar on the last short server page of a larger secondary list', () => {
    const wrapper = mountList({
      compact: true,
      serverSide: true,
      total: 55,
      rows: rows.slice(0, 5),
    });
    expect(wrapper.findComponent(ListToolbar).exists()).toBe(true);
    wrapper.unmount();
  });

  it('keeps a secondary list compact below 25 rows and keeps loading and empty states', async () => {
    const wrapper = mountList({ compact: true, rows: [], isLoading: true });
    expect(wrapper.findComponent(ListToolbar).exists()).toBe(false);
    expect(wrapper.findAll('[data-loading-row]')).toHaveLength(8);
    await wrapper.setProps({ isLoading: false, emptyMessage: 'No people' });
    expect(wrapper.text()).toContain('No people');
    wrapper.unmount();
  });
});

it('shows the remote whole count separately from filtered pages and clears context through its owner once', () => {
  const wrapper = mountList({
    serverSide: true,
    rows: rows.slice(0, 3),
    total: 3,
    unfilteredTotal: 60,
    contextFiltered: true,
  });
  const toolbar = wrapper.getComponent(ListToolbar);
  expect(toolbar.props('count')).toBe(3);
  expect(toolbar.props('totalCount')).toBe(60);
  expect(toolbar.props('contextFiltered')).toBe(true);
  toolbar.vm.$emit('clear');
  expect(wrapper.emitted('clear')).toEqual([[]]);
  wrapper.unmount();
});

it('passes the current page to bulk selection after filtering and sorting', async () => {
  const wrapper = mountList({ selectable: '' });
  const toolbar = wrapper.getComponent(ListToolbar);
  await toolbar.vm.$emit('filterChange', 'status', ['open']);
  const table = wrapper.getComponent(CompactTable);
  expect(table.props('selectable')).toBe(true);
  expect(wrapper.getComponent(PaginationFooter).classes()).toContain(
    'md:!ps-[3.25rem]'
  );
  await table.vm.$emit('update:sort', { sort: 'name', order: '' });
  await wrapper
    .getComponent(PaginationFooter)
    .vm.$emit('update:currentPage', 2);
  const visibleRows = table.props('rows');
  expect(visibleRows).toHaveLength(5);
  expect(visibleRows.every(row => row.status === 'open')).toBe(true);
  await table.vm.$emit('toggleAll', true);
  expect(wrapper.emitted('toggleAll')).toEqual([[true, visibleRows]]);
  wrapper.unmount();
});

it('keeps search, filters, sorting and paging when the list is not a table', async () => {
  const wrapper = mountList(
    { stateKey: 'custom-body' },
    { body: '<template #body="{ rows }"><p>{{ rows[0]?.name }}</p></template>' }
  );
  expect(wrapper.findComponent(CompactTable).exists()).toBe(false);
  const toolbar = wrapper.getComponent(ListToolbar);
  expect(toolbar.props('filters').map(filter => filter.key)).toEqual([
    'list-table-sort',
    'status',
  ]);
  toolbar.vm.$emit('filterChange', 'list-table-sort', 'name');
  await wrapper.vm.$nextTick();
  expect(wrapper.get('p').text()).toBe('Person 01');
  toolbar.vm.$emit('update:searchQuery', 'Person 42');
  await wrapper.vm.$nextTick();
  expect(wrapper.get('p').text()).toBe('Person 42');
  expect(wrapper.getComponent(PaginationFooter).props('totalItems')).toBe(1);
  wrapper.unmount();
});
