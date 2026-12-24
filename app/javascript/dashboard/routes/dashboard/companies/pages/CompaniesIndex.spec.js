import { shallowMount, flushPromises } from '@vue/test-utils';
import { computed, ref } from 'vue';
import CompaniesIndex from './CompaniesIndex.vue';

const { get, account } = vi.hoisted(() => ({
  get: vi.fn(),
  account: { current: null },
}));
vi.mock('dashboard/stores/companies', () => ({
  useCompaniesStore: () => ({
    get,
    getCompaniesList: [],
    getMeta: {},
    getUIFlags: {},
  }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: computed(() => account.current.value),
    isCloudFeatureEnabled: () => !!account.current.value.companies,
  }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: ref({}), updateUISettings: vi.fn() }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ query: {}, params: { accountId: 1 } }),
  useRouter: () => ({ replace: vi.fn() }),
}));

beforeEach(() => {
  get.mockReset();
  account.current = ref({ id: 1 });
});

it('waits for the account on a page reload and then loads Companies', async () => {
  account.current.value = {};
  const wrapper = shallowMount(CompaniesIndex);
  await flushPromises();
  expect(wrapper.text()).not.toContain('COMPANIES.DISABLED');
  account.current.value = { id: 1, companies: true };
  await flushPromises();
  expect(get).toHaveBeenCalledTimes(1);
  wrapper.unmount();
});

it('explains disabled Companies without fetching or offering Retry', async () => {
  const wrapper = shallowMount(CompaniesIndex);
  await flushPromises();
  expect(get).not.toHaveBeenCalled();
  expect(wrapper.text()).toContain('COMPANIES.DISABLED');
  expect(wrapper.find('load-error-notice-stub').exists()).toBe(false);
  expect(wrapper.find('companies-list-layout-stub').exists()).toBe(false);
  wrapper.unmount();
});
