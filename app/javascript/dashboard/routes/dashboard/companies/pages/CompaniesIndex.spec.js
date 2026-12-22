import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import CompaniesIndex from './CompaniesIndex.vue';

const { get } = vi.hoisted(() => ({ get: vi.fn() }));
vi.mock('dashboard/stores/companies', () => ({
  useCompaniesStore: () => ({
    get,
    getCompaniesList: [],
    getMeta: {},
    getUIFlags: {},
  }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ isCloudFeatureEnabled: () => false }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: ref({}), updateUISettings: vi.fn() }),
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({ query: {}, params: { accountId: 1 } }),
  useRouter: () => ({ replace: vi.fn() }),
}));

it('explains disabled Companies without fetching or offering Retry', async () => {
  const wrapper = shallowMount(CompaniesIndex);
  await flushPromises();
  expect(get).not.toHaveBeenCalled();
  expect(wrapper.text()).toContain('COMPANIES.DISABLED');
  expect(wrapper.find('load-error-notice-stub').exists()).toBe(false);
  expect(wrapper.find('companies-list-layout-stub').exists()).toBe(false);
  wrapper.unmount();
});
