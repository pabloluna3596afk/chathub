import { shallowMount, flushPromises } from '@vue/test-utils';
import { computed, reactive, ref } from 'vue';
import ContactsIndex from './ContactsIndex.vue';
import ContactsListLayout from 'dashboard/components-next/Contacts/ContactsListLayout.vue';

const mocks = vi.hoisted(() => ({ dispatch: vi.fn(), replace: vi.fn() }));
let route;
let getters;
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ replace: mocks.replace }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: mocks.dispatch }),
  useMapGetter: key => computed(() => getters[key]),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useContactOwner', () => ({
  useContactOwner: () => ({ contactOwnerEnabled: ref(true) }),
  hasContactOwnerFilter: () => false,
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: ref({}), updateUISettings: vi.fn() }),
}));
vi.mock('dashboard/components-next/Contacts/ContactsListLayout.vue', () => ({
  default: { name: 'ContactsListLayout', template: '<div><slot /></div>' },
}));
vi.mock('dashboard/components-next/Contacts/Pages/ContactsList.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock('../components/ContactsBulkActionBar.vue', () => ({
  default: { template: '<div />' },
}));
vi.mock(
  'dashboard/components-next/Contacts/EmptyState/ContactEmptyState.vue',
  () => ({
    default: { template: '<div />' },
  })
);

const queryPayload = {
  payload: [
    {
      attribute_key: 'email',
      filter_operator: 'contains',
      values: ['example'],
      query_operator: null,
    },
  ],
};
const listCalls = () =>
  mocks.dispatch.mock.calls.filter(([key]) =>
    [
      'contacts/get',
      'contacts/filter',
      'contacts/search',
      'contacts/active',
    ].includes(key)
  );
let wrapper;
beforeEach(() => {
  vi.useFakeTimers();
  route = reactive({
    name: 'contacts_dashboard_index',
    params: { accountId: '1' },
    query: {},
  });
  getters = reactive({
    'contacts/getContactsList': [],
    'contacts/getUIFlags': { isFetching: false },
    'customViews/getUIFlags': { isFetching: false },
    'customViews/getContactCustomViews': [],
    'contacts/getAppliedContactFilters': [],
    'contacts/getMeta': { currentPage: 1, count: 0 },
  });
  mocks.dispatch.mockReset().mockResolvedValue();
  mocks.replace.mockReset().mockImplementation(({ query }) => {
    route.query = query;
    return Promise.resolve();
  });
});
afterEach(() => {
  wrapper?.unmount();
  vi.useRealTimers();
});

it('starts one list request before children mount and without auxiliary responses', async () => {
  getters['customViews/getUIFlags'].isFetching = true;
  mocks.dispatch.mockImplementation(() => new Promise(() => {}));
  wrapper = shallowMount(ContactsIndex, {
    global: {
      stubs: {
        ContactsListLayout: {
          mounted() {
            expect(listCalls()).toHaveLength(1);
            mocks.dispatch('agents/get');
            mocks.dispatch('attributes/get');
          },
          template: '<div />',
        },
      },
    },
  });
  await flushPromises();
  expect(listCalls()).toEqual([
    [
      'contacts/get',
      {
        page: 1,
        sortAttr: '-last_activity_at',
        label: undefined,
        perPage: 15,
      },
    ],
  ]);
  expect(
    mocks.dispatch.mock.calls.filter(([key]) => key === 'attributes/get')
  ).toHaveLength(1);
});

it.each([
  [
    'label',
    'contacts_dashboard_labels_index',
    { label: 'vip' },
    {},
    'contacts/get',
  ],
  ['active', 'contacts_dashboard_active', {}, {}, 'contacts/active'],
  [
    'search',
    'contacts_dashboard_index',
    {},
    { search: 'Ana', page: '2' },
    'contacts/search',
  ],
  ['page', 'contacts_dashboard_index', {}, { page: '3' }, 'contacts/get'],
  [
    'segment',
    'contacts_dashboard_segments_index',
    { segmentId: '7' },
    {},
    'contacts/filter',
  ],
])(
  'requests the correct %s context once',
  async (_, name, params, query, action) => {
    Object.assign(route, {
      name,
      params: { accountId: '1', ...params },
      query,
    });
    getters['customViews/getContactCustomViews'] = [
      { id: 7, query: queryPayload },
    ];
    wrapper = shallowMount(ContactsIndex);
    await vi.advanceTimersByTimeAsync(300);
    await flushPromises();
    expect(listCalls()).toEqual([
      [
        action,
        {
          page: Number(query.page || 1),
          sortAttr: '-last_activity_at',
          perPage: 15,
          ...(action === 'contacts/active' ? {} : { label: params.label }),
          ...(action === 'contacts/search'
            ? { search: 'Ana', append: false }
            : {}),
          ...(action === 'contacts/filter' ? { queryPayload } : {}),
        },
      ],
    ]);
  }
);

it('waits only for the selected segment query, then requests it once', async () => {
  route.params.segmentId = '7';
  route.name = 'contacts_dashboard_segments_index';
  getters['customViews/getUIFlags'].isFetching = true;
  wrapper = shallowMount(ContactsIndex);
  expect(listCalls()).toHaveLength(0);
  getters['customViews/getContactCustomViews'] = [
    { id: 7, query: queryPayload },
  ];
  await flushPromises();
  expect(listCalls()).toHaveLength(1);
  expect(listCalls()[0][0]).toBe('contacts/filter');
});

it('does not let segment loading block ordinary pagination or route changes', async () => {
  getters['customViews/getUIFlags'].isFetching = true;
  wrapper = shallowMount(ContactsIndex);
  await flushPromises();
  mocks.dispatch.mockClear();
  wrapper.findComponent(ContactsListLayout).vm.$emit('update:currentPage', 3);
  await flushPromises();
  expect(listCalls()).toHaveLength(1);
  expect(listCalls()[0][1].page).toBe(3);
  mocks.dispatch.mockClear();
  getters['contacts/getUIFlags'].isFetching = true;
  route.params.label = 'vip';
  await flushPromises();
  expect(listCalls()).toHaveLength(1);
  expect(listCalls()[0][1].label).toBe('vip');
});

it('applies a filter with one request', async () => {
  wrapper = shallowMount(ContactsIndex);
  await flushPromises();
  mocks.dispatch.mockClear();
  getters['contacts/getAppliedContactFilters'] = [{ attributeKey: 'email' }];
  wrapper
    .findComponent(ContactsListLayout)
    .vm.$emit('applyFilter', queryPayload);
  await flushPromises();
  expect(listCalls()).toEqual([
    [
      'contacts/filter',
      {
        page: 1,
        sortAttr: '-last_activity_at',
        label: undefined,
        perPage: 15,
        queryPayload,
      },
    ],
  ]);
});

it('searches once after input debounce and URL synchronization', async () => {
  wrapper = shallowMount(ContactsIndex);
  await flushPromises();
  mocks.dispatch.mockClear();
  wrapper.findComponent(ContactsListLayout).vm.$emit('search', 'Ana');
  await vi.advanceTimersByTimeAsync(300);
  await flushPromises();
  expect(listCalls()).toEqual([
    [
      'contacts/search',
      {
        page: 1,
        sortAttr: '-last_activity_at',
        label: undefined,
        perPage: 15,
        search: 'Ana',
        append: false,
      },
    ],
  ]);
});

it('clears search and changes context together without duplicate requests', async () => {
  route.query = { search: 'Ana' };
  wrapper = shallowMount(ContactsIndex);
  await vi.advanceTimersByTimeAsync(300);
  await flushPromises();
  mocks.dispatch.mockClear();
  route.params.label = 'vip';
  route.query = {};
  await flushPromises();
  expect(listCalls()).toHaveLength(1);
  expect(listCalls()[0]).toEqual([
    'contacts/get',
    {
      page: 1,
      sortAttr: '-last_activity_at',
      label: 'vip',
      perPage: 15,
    },
  ]);
});

it('does not restore an old page URL when an earlier request finishes', async () => {
  let resolveOld;
  mocks.dispatch.mockImplementation(key => {
    if (key === 'contacts/get')
      return new Promise(resolve => {
        resolveOld = resolve;
      });
    return Promise.resolve();
  });
  wrapper = shallowMount(ContactsIndex);
  const finishOld = resolveOld;
  await flushPromises();
  wrapper.findComponent(ContactsListLayout).vm.$emit('update:currentPage', 3);
  await flushPromises();
  expect(route.query.page).toBe('3');
  finishOld();
  await flushPromises();
  expect(route.query.page).toBe('3');
  resolveOld();
});

it('clears the search input with exactly one list request', async () => {
  route.query = { search: 'Ana' };
  wrapper = shallowMount(ContactsIndex);
  await vi.advanceTimersByTimeAsync(300);
  await flushPromises();
  mocks.dispatch.mockClear();
  wrapper.findComponent(ContactsListLayout).vm.$emit('search', '');
  await vi.advanceTimersByTimeAsync(300);
  await flushPromises();
  expect(listCalls()).toEqual([
    [
      'contacts/get',
      {
        page: 1,
        sortAttr: '-last_activity_at',
        label: undefined,
        perPage: 15,
      },
    ],
  ]);
});

describe('search together with filters', () => {
  const filters = [
    {
      attribute_key: 'email',
      filter_operator: 'contains',
      values: ['example'],
    },
  ];
  const layout = () => wrapper.findComponent(ContactsListLayout);
  const settle = async () => {
    await vi.advanceTimersByTimeAsync(300);
    await flushPromises();
  };

  beforeEach(async () => {
    wrapper = shallowMount(ContactsIndex);
    await flushPromises();
    getters['contacts/getAppliedContactFilters'] = filters;
    mocks.dispatch.mockClear();
  });

  it('narrows the filtered list without clearing the filters', async () => {
    layout().vm.$emit('search', 'jose');
    await settle();

    expect(listCalls()).toHaveLength(1);
    expect(listCalls()[0][0]).toBe('contacts/filter');
    expect(listCalls()[0][1]).toMatchObject({ page: 1, search: 'jose' });
    expect(listCalls()[0][1].queryPayload.payload).toHaveLength(1);
    expect(mocks.dispatch).not.toHaveBeenCalledWith(
      'contacts/clearContactFilters'
    );
    expect(route.query.search).toBe('jose');
  });

  it('keeps the search when changing page or applying other filters', async () => {
    layout().vm.$emit('search', 'jose');
    await settle();
    mocks.dispatch.mockClear();

    layout().vm.$emit('update:currentPage', 2);
    await settle();
    expect(listCalls()[0][1]).toMatchObject({ page: 2, search: 'jose' });

    mocks.dispatch.mockClear();
    layout().vm.$emit('applyFilter', queryPayload);
    await settle();
    expect(listCalls()).toHaveLength(1);
    expect(listCalls()[0][1]).toMatchObject({ page: 1, search: 'jose' });
    expect(route.query.search).toBe('jose');
  });

  it('keeps the filters when the search is emptied', async () => {
    layout().vm.$emit('search', 'jose');
    await settle();
    mocks.dispatch.mockClear();

    layout().vm.$emit('search', '');
    await settle();
    expect(listCalls()).toHaveLength(1);
    expect(listCalls()[0][0]).toBe('contacts/filter');
    expect(listCalls()[0][1]).not.toHaveProperty('search');
    expect(route.query).not.toHaveProperty('search');
  });

  it('keeps the search when the filters are cleared', async () => {
    layout().vm.$emit('search', 'jose');
    await settle();
    mocks.dispatch.mockImplementation(key => {
      if (key === 'contacts/clearContactFilters')
        getters['contacts/getAppliedContactFilters'] = [];
      return Promise.resolve();
    });
    mocks.dispatch.mockClear();

    layout().vm.$emit('clearFilters');
    await settle();
    expect(listCalls()).toHaveLength(1);
    expect(listCalls()[0][0]).toBe('contacts/search');
    expect(listCalls()[0][1]).toMatchObject({ search: 'jose' });
  });
});
