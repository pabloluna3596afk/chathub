import { computed, ref } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import SettingsPageLayout from './SettingsPageLayout.vue';

const state = vi.hoisted(() => ({ admin: true, shopify: true }));
vi.mock('dashboard/components-next/captain/PageLayout.vue', () => ({
  default: { name: 'PageLayout', template: '<div><slot name="body" /></div>' },
}));
vi.mock('vue-router', () => ({
  useRoute: () => ({
    name: 'captain_assistants_settings_index',
    params: { accountId: '1', assistantId: '3' },
  }),
  useRouter: () => ({ push: vi.fn() }),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: computed(() => state.admin) }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    isCloudFeatureEnabled: feature =>
      feature === FEATURE_FLAGS.SHOPIFY && state.shopify,
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref({ fetchingItem: false }),
}));
vi.mock(
  'dashboard/routes/dashboard/captain/assistants/settings/useAssistantSettings',
  () => ({
    useAssistantSettings: () => ({ assistant: ref({}) }),
  })
);

describe('Shopify catalog navigation', () => {
  it.each([
    [true, true, true],
    [false, true, false],
    [true, false, false],
  ])('admin=%s, Shopify=%s exposes catalog=%s', (admin, shopify, visible) => {
    Object.assign(state, { admin, shopify });
    const wrapper = shallowMount(SettingsPageLayout, {
      props: { heading: 'Settings' },
      global: {
        stubs: { PageLayout: { template: '<div><slot name="body" /></div>' } },
      },
    });
    const tabs = wrapper.findComponent({ name: 'VerticalTabs' }).props('tabs');
    const catalogIndex = tabs.findIndex(
      tab => tab.id === 'captain_assistants_settings_shopify_catalog_index'
    );
    expect(catalogIndex >= 0).toBe(visible);
    if (visible)
      expect(tabs[catalogIndex - 1].id).toBe(
        'captain_assistants_settings_appointments_index'
      );
    wrapper.unmount();
  });
});
