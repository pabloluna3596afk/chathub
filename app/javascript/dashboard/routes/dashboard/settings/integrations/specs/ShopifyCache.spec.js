import { shallowMount, flushPromises } from '@vue/test-utils';
import Shopify from '../Shopify.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import IntegrationsAPI from 'dashboard/api/integrations';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';

const { commit, dispatch } = vi.hoisted(() => ({
  commit: vi.fn(),
  dispatch: vi.fn(),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ commit, dispatch }),
}));
vi.mock('vue-router', async importOriginal => {
  const actual = await importOriginal();
  return {
    ...actual,
    useRoute: () => ({ params: { accountId: 1 } }),
    useRouter: () => ({ replace: vi.fn() }),
  };
});
vi.mock('dashboard/api/integrations', () => ({ default: { delete: vi.fn() } }));
vi.mock('dashboard/api/integrations/shopifyNotices', () => ({
  default: { get: vi.fn(), deliveries: vi.fn() },
}));

it.each([true, false])(
  'clears cached orders only after a successful disconnect: %s',
  async success => {
    ShopifyNoticesAPI.get.mockResolvedValue({
      data: { connected: true, exports: [], config: {}, inboxes: [] },
    });
    ShopifyNoticesAPI.deliveries.mockResolvedValue({ data: [] });
    if (success) IntegrationsAPI.delete.mockResolvedValue({});
    else IntegrationsAPI.delete.mockRejectedValue(new Error('Unavailable'));
    const wrapper = shallowMount(Shopify, {
      global: {
        stubs: {
          SettingsLayout: {
            template: '<div><slot name="body" /><slot /></div>',
          },
          Dialog: {
            template: '<div />',
            methods: { close() {} },
          },
        },
      },
    });
    await flushPromises();
    wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(IntegrationsAPI.delete).toHaveBeenCalledWith('shopify');
    if (success) {
      expect(commit).toHaveBeenCalledWith('shopifyOrders/clear');
      expect(dispatch).toHaveBeenCalledWith('integrations/get');
    } else {
      expect(commit).not.toHaveBeenCalled();
      expect(dispatch).not.toHaveBeenCalled();
    }
    wrapper.unmount();
  }
);
