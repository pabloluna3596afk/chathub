import { mount, flushPromises, config } from '@vue/test-utils';
import { computed, reactive } from 'vue';
import { createI18n } from 'vue-i18n';
import en from 'dashboard/i18n/locale/en/integrations.json';
import es from 'dashboard/i18n/locale/es/integrations.json';
import CatalogAPI from 'dashboard/api/captain/shopifyCatalog';
import IntegrationsAPI from 'dashboard/api/integrations';
import ShopifyCatalog from './ShopifyCatalog.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';

const route = reactive({ params: { accountId: '1', assistantId: '3' } });
vi.mock('vue-router', () => ({
  useRoute: () => route,
  onBeforeRouteLeave: vi.fn(),
  onBeforeRouteUpdate: vi.fn(),
}));
vi.mock(
  'dashboard/components-next/captain/pageComponents/assistant/settings/SettingsPageLayout.vue',
  () => ({
    default: { name: 'SettingsPageLayout', template: '<div><slot /></div>' },
  })
);
vi.mock('./useAssistantSettings', () => ({
  useAssistantSettings: () => ({
    assistantId: computed(() => Number(route.params.assistantId)),
  }),
}));
vi.mock('dashboard/api/captain/shopifyCatalog', () => ({
  default: {
    getCatalog: vi.fn(),
    updateCatalog: vi.fn(),
    search: vi.fn(),
    sync: vi.fn(),
  },
}));
vi.mock('dashboard/api/integrations', () => ({
  default: { connectShopify: vi.fn() },
}));

const catalog = {
  enabled: false,
  source: 'live',
  connected: true,
  reconnect_required: false,
  shop_domain: 'ropa.myshopify.com',
  last_synced_at: null,
  product_count: 0,
  sync_status: 'idle',
  error: null,
};
const product = {
  id: 'gid://shopify/Product/1',
  title: 'Camisa',
  description: 'Algodón suave',
  url: 'https://ropa.com/products/camisa',
  image_url: 'https://cdn.shopify.com/camisa.jpg',
  product_type: 'Camisas',
  collections: [{ id: '1', title: 'Verano' }],
  tags: ['algodón'],
  variants: [
    {
      id: 'gid://shopify/ProductVariant/1',
      title: 'Azul / M',
      sku: 'CAM-A-M',
      options: [{ name: 'Color', value: 'Azul' }],
      price: '39.90',
      compare_at_price: '49.90',
      currency: 'USD',
      available: true,
      inventory_quantity: 8,
    },
  ],
  variants_truncated: false,
};
const results = {
  products: [product],
  source: 'live',
  updated_at: '2026-12-14T05:00:00Z',
  cached: false,
  reconnect_required: false,
  incomplete: false,
  products_truncated: false,
};
const originalPlugins = config.global.plugins;
afterEach(() => {
  config.global.plugins = originalPlugins;
});
const mountPage = (locale = 'en', realCombo = false) => {
  config.global.plugins = [
    createI18n({
      legacy: false,
      locale,
      missingWarn: false,
      fallbackWarn: false,
      messages: { en, es },
    }),
  ];
  return mount(ShopifyCatalog, {
    global: {
      stubs: {
        SettingsPageLayout: { template: '<div><slot /></div>' },
        UnsavedChangesGuard: true,
        ComboBox: realCombo
          ? false
          : {
              name: 'ComboBox',
              props: ['modelValue', 'options', 'label'],
              emits: ['update:modelValue'],
              template: '<div />',
            },
        RouterLink: {
          name: 'RouterLink',
          props: ['to'],
          template: '<a><slot /></a>',
        },
      },
    },
  });
};
const button = (wrapper, text) =>
  wrapper.findAll('button').find(item => item.text() === text);
const search = async wrapper => {
  await wrapper.get('input:not([type="checkbox"])').setValue('Camisa');
  await wrapper.get('form').trigger('submit');
  await flushPromises();
};

describe('Shopify catalog settings', () => {
  beforeEach(() => {
    route.params.assistantId = '3';
    CatalogAPI.getCatalog.mockResolvedValue({ data: { ...catalog } });
    CatalogAPI.search.mockResolvedValue({ data: { ...results } });
  });

  it('keeps catalog checkbox changes local until Save in both directions', async () => {
    CatalogAPI.updateCatalog.mockImplementation((_assistantId, settings) =>
      Promise.resolve({ data: { ...catalog, ...settings } })
    );
    const wrapper = mountPage('es');
    await flushPromises();
    const toggle = wrapper.get('input[type="checkbox"]');
    expect(toggle.attributes('aria-label')).toBe('Usar productos de Shopify');
    expect(toggle.attributes('type')).toBe('checkbox');
    expect(toggle.element.checked).toBe(false);
    await toggle.setValue(!toggle.element.checked);
    expect(toggle.element.checked).toBe(true);
    expect(CatalogAPI.updateCatalog).not.toHaveBeenCalled();
    await wrapper.findComponent(SaveBar).vm.$emit('save');
    await flushPromises();
    expect(CatalogAPI.updateCatalog).toHaveBeenLastCalledWith(
      3,
      { enabled: true, source: 'live' },
      { signal: expect.any(AbortSignal) }
    );
    await toggle.setValue(!toggle.element.checked);
    expect(toggle.element.checked).toBe(false);
    expect(CatalogAPI.updateCatalog).toHaveBeenCalledTimes(1);
    await wrapper.findComponent(SaveBar).vm.$emit('save');
    await flushPromises();
    expect(CatalogAPI.updateCatalog).toHaveBeenLastCalledWith(
      3,
      { enabled: false, source: 'live' },
      { signal: expect.any(AbortSignal) }
    );
    wrapper.unmount();
  });

  it('uses the shared source menu with a recommended live choice', async () => {
    const wrapper = mountPage('es', true);
    await flushPromises();
    const trigger = wrapper.get('[aria-haspopup="listbox"]');
    expect(trigger.text()).toContain('Consulta en vivo (Recomendado)');
    await trigger.trigger('click');
    await flushPromises();
    const options = wrapper.findAll('[role="option"]');
    expect(options).toHaveLength(2);
    await options
      .find(option => option.text().includes('Copia sincronizada'))
      .trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Guarda los cambios');
    expect(wrapper.find('select').exists()).toBe(false);
    wrapper.unmount();
  });

  it('loads saved settings and allows an admin search while disabled', async () => {
    const wrapper = mountPage();
    expect(wrapper.text()).toContain('Loading catalog settings');
    await flushPromises();
    expect(wrapper.get('input[type="checkbox"]').element.checked).toBe(false);
    await search(wrapper);
    expect(CatalogAPI.search).toHaveBeenCalledWith(3, 'Camisa', {
      signal: expect.any(AbortSignal),
    });
    expect(wrapper.text()).toContain('Camisa');
    expect(wrapper.text()).toContain('SKU: CAM-A-M');
    expect(wrapper.text()).toContain('39.90 USD');
    expect(wrapper.text()).toContain('Previously 49.90 USD');
    expect(wrapper.text()).toContain('Total inventory: 8');
    expect(wrapper.text()).toContain('Verano');
    expect(wrapper.get('img').attributes('width')).toBe('64');
    expect(wrapper.get('a[target="_blank"]').attributes('href')).toBe(
      product.url
    );
    expect(wrapper.text()).not.toContain('gid://');
    wrapper.unmount();
  });

  it('blocks search with a dirty source and saves the documented payload', async () => {
    CatalogAPI.updateCatalog.mockResolvedValue({
      data: { ...catalog, source: 'synced', enabled: true },
    });
    const wrapper = mountPage();
    await flushPromises();
    wrapper
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', 'synced');
    await wrapper.get('input[type="checkbox"]').setValue(true);
    expect(wrapper.text()).toContain('Save your changes');
    await search(wrapper);
    expect(CatalogAPI.search).not.toHaveBeenCalled();
    await wrapper.findComponent(SaveBar).vm.$emit('save');
    await flushPromises();
    expect(CatalogAPI.updateCatalog).toHaveBeenCalledWith(
      3,
      { enabled: true, source: 'synced' },
      { signal: expect.any(AbortSignal) }
    );
    expect(wrapper.text()).toContain('Changes saved.');
    expect(wrapper.text()).not.toContain('Save your changes');
    wrapper.unmount();
  });

  it.each([
    { incomplete: true },
    { products_truncated: true },
    { products: [{ ...product, variants_truncated: true }] },
  ])('asks for a narrower query for partial results: %j', async flags => {
    CatalogAPI.search.mockResolvedValue({ data: { ...results, ...flags } });
    const wrapper = mountPage();
    await flushPromises();
    await search(wrapper);
    expect(wrapper.text()).toContain('Refine your search with a SKU');
    wrapper.unmount();
  });

  it('distinguishes an incomplete empty copy from no matches', async () => {
    CatalogAPI.search.mockResolvedValue({
      data: {
        ...results,
        products: [],
        incomplete: true,
        incomplete_reason: 'not_synced',
      },
    });
    const wrapper = mountPage();
    await flushPromises();
    await search(wrapper);
    expect(wrapper.text()).toContain('There is no synced copy yet');
    expect(wrapper.text()).not.toContain('No matches for this search');
    wrapper.unmount();
  });

  it('renders an exhaustive empty result', async () => {
    CatalogAPI.search.mockResolvedValue({ data: { ...results, products: [] } });
    const wrapper = mountPage();
    await flushPromises();
    await search(wrapper);
    expect(wrapper.text()).toContain('No matches for this search');
    wrapper.unmount();
  });

  it('links disconnected accounts to the existing Shopify integration', async () => {
    CatalogAPI.getCatalog.mockResolvedValue({
      data: { ...catalog, connected: false },
    });
    const wrapper = mountPage();
    await flushPromises();
    expect(wrapper.findComponent({ name: 'RouterLink' }).props('to')).toEqual({
      name: 'settings_integrations_shopify',
      params: { accountId: '1' },
    });
    expect(
      wrapper.get('input:not([type="checkbox"])').attributes('disabled')
    ).toBeDefined();
    wrapper.unmount();
  });

  it('requests reconnect for old scopes without offering sync', async () => {
    CatalogAPI.getCatalog.mockResolvedValue({
      data: { ...catalog, source: 'synced', reconnect_required: true },
    });
    const wrapper = mountPage('es');
    await flushPromises();
    expect(
      button(wrapper, 'Reconectar para dar permiso de productos')
    ).toBeDefined();
    expect(button(wrapper, 'Sincronizar productos')).toBeUndefined();
    expect(
      wrapper.get('input:not([type="checkbox"])').attributes('disabled')
    ).toBeDefined();
    wrapper.unmount();
  });

  it('reuses the existing Shopify OAuth API and lets the admin retry a failure', async () => {
    CatalogAPI.getCatalog.mockResolvedValue({
      data: { ...catalog, reconnect_required: true },
    });
    IntegrationsAPI.connectShopify.mockRejectedValue(new Error('network'));
    const wrapper = mountPage();
    await flushPromises();
    await button(wrapper, 'Reconnect to grant product access').trigger('click');
    await flushPromises();
    expect(IntegrationsAPI.connectShopify).toHaveBeenCalledWith({
      shopDomain: 'ropa.myshopify.com',
    });
    expect(wrapper.get('[role="alert"]').text()).toContain('Please try again');
    expect(
      button(wrapper, 'Reconnect to grant product access').attributes(
        'disabled'
      )
    ).toBeUndefined();
    wrapper.unmount();
  });

  it('starts an asynchronous sync and refreshes explicitly without polling', async () => {
    CatalogAPI.getCatalog.mockResolvedValue({
      data: { ...catalog, source: 'synced' },
    });
    CatalogAPI.sync.mockResolvedValue({
      data: { ...catalog, source: 'synced', sync_status: 'queued' },
    });
    const wrapper = mountPage();
    await flushPromises();
    await button(wrapper, 'Sync products').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Synchronization queued');
    expect(
      button(wrapper, 'Sync products').attributes('disabled')
    ).toBeDefined();
    expect(CatalogAPI.getCatalog).toHaveBeenCalledTimes(1);
    CatalogAPI.getCatalog.mockResolvedValue({
      data: {
        ...catalog,
        source: 'synced',
        sync_status: 'completed',
        product_count: 28,
      },
    });
    await button(wrapper, 'Refresh status').trigger('click');
    await flushPromises();
    expect(wrapper.text()).toContain('Synchronization completed');
    expect(wrapper.text()).toContain('Products: 28');
    wrapper.unmount();
  });

  it('preserves a dirty draft when refreshing a failed sync', async () => {
    CatalogAPI.getCatalog.mockResolvedValue({
      data: {
        ...catalog,
        source: 'synced',
        sync_status: 'failed',
        error: 'catalog_unavailable',
      },
    });
    const wrapper = mountPage();
    await flushPromises();
    expect(wrapper.text()).toContain('Try syncing again');
    wrapper
      .findComponent({ name: 'ComboBox' })
      .vm.$emit('update:modelValue', 'live');
    await flushPromises();
    await button(wrapper, 'Refresh status').trigger('click');
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'ComboBox' }).props('modelValue')
    ).toBe('live');
    expect(wrapper.text()).toContain('Save your changes');
    wrapper.unmount();
  });

  it.each([401, 403])('shows permission errors for status %s', async status => {
    CatalogAPI.getCatalog.mockRejectedValue({ response: { status } });
    const wrapper = mountPage();
    await flushPromises();
    expect(wrapper.get('[role="alert"]').text()).toContain(
      'You do not have permission'
    );
    expect(button(wrapper, 'Refresh status')).toBeDefined();
    wrapper.unmount();
  });

  it('shows a recoverable provider failure without exposing technical errors', async () => {
    CatalogAPI.search.mockRejectedValue({
      response: { status: 503 },
      message: 'catalog_unavailable',
    });
    const wrapper = mountPage();
    await flushPromises();
    await search(wrapper);
    expect(wrapper.get('[role="alert"]').text()).toContain('Please try again');
    expect(wrapper.text()).not.toContain('catalog_unavailable');
    wrapper.unmount();
  });

  it('cancels a search when its query changes and allows the new query afterward', async () => {
    let resolveSearch;
    CatalogAPI.search.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveSearch = resolve;
        })
    );
    const wrapper = mountPage();
    await flushPromises();
    await wrapper.get('input:not([type="checkbox"])').setValue('Camisa');
    await wrapper.get('form').trigger('submit');
    const { signal } = CatalogAPI.search.mock.calls[0][2];
    await wrapper.get('input:not([type="checkbox"])').setValue('Pantalón');
    resolveSearch({ data: results });
    await flushPromises();
    expect(signal.aborted).toBe(true);
    expect(wrapper.get('input:not([type="checkbox"])').element.value).toBe(
      'Pantalón'
    );
    expect(wrapper.text()).not.toContain('CAM-A-M');
    expect(wrapper.text()).not.toContain('Source: Live lookup');

    CatalogAPI.search.mockResolvedValue({
      data: {
        ...results,
        products: [{ ...product, title: 'Pantalón', variants: [] }],
      },
    });
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(CatalogAPI.search).toHaveBeenLastCalledWith(3, 'Pantalón', {
      signal: expect.any(AbortSignal),
    });
    expect(wrapper.get('article').text()).toContain('Pantalón');
    expect(wrapper.text()).not.toContain('CAM-A-M');
    wrapper.unmount();
  });

  it('clears completed results when the query is edited', async () => {
    const wrapper = mountPage();
    await flushPromises();
    await search(wrapper);
    expect(wrapper.text()).toContain('CAM-A-M');
    await wrapper.get('input:not([type="checkbox"])').setValue('Pantalón');
    expect(wrapper.find('article').exists()).toBe(false);
    expect(wrapper.text()).not.toContain('Source: Live lookup');
    expect(CatalogAPI.search).toHaveBeenCalledTimes(1);
    wrapper.unmount();
  });

  it('cancels a search when switching assistants and ignores its late response', async () => {
    let resolveSearch;
    CatalogAPI.search.mockImplementation(
      () =>
        new Promise(resolve => {
          resolveSearch = resolve;
        })
    );
    const wrapper = mountPage();
    await flushPromises();
    await wrapper.get('input:not([type="checkbox"])').setValue('Camisa');
    await wrapper.get('form').trigger('submit');
    const { signal } = CatalogAPI.search.mock.calls[0][2];
    route.params.assistantId = '8';
    await flushPromises();
    expect(signal.aborted).toBe(true);
    expect(CatalogAPI.getCatalog).toHaveBeenLastCalledWith(8, {
      signal: expect.any(AbortSignal),
    });
    resolveSearch({ data: results });
    await flushPromises();
    expect(wrapper.text()).not.toContain('CAM-A-M');
    expect(wrapper.get('input:not([type="checkbox"])').element.value).toBe('');
    wrapper.unmount();
  });

  it('ignores a late settings response for a previous assistant', async () => {
    let resolveOld;
    CatalogAPI.getCatalog.mockImplementationOnce(
      () =>
        new Promise(resolve => {
          resolveOld = resolve;
        })
    );
    const wrapper = mountPage();
    route.params.assistantId = '9';
    await flushPromises();
    resolveOld({ data: { ...catalog, shop_domain: 'old.myshopify.com' } });
    await flushPromises();
    expect(wrapper.text()).toContain('ropa.myshopify.com');
    expect(wrapper.text()).not.toContain('old.myshopify.com');
    wrapper.unmount();
  });
});
