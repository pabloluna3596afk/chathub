/* global axios */
import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ShopifyInstallation from '../ShopifyInstallation.vue';
import {
  captureShopifyInstallation,
  clearShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

const user = ref({});
const replace = vi.fn();
const first = { id: 1, name: 'First', role: 'administrator', status: 'active' };
const second = {
  id: 4,
  name: 'Second',
  role: 'administrator',
  status: 'active',
};
const wrappers = [];

vi.mock('dashboard/composables/store', () => ({ useMapGetter: () => user }));
vi.mock('vue-router', () => ({ useRouter: () => ({ replace }) }));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${params.shop} → ${params.account}` : key),
  }),
}));

const mountInstallation = () => {
  const wrapper = mount(ShopifyInstallation, {
    global: {
      stubs: {
        Button: {
          props: ['label', 'disabled'],
          template: '<button :disabled="disabled">{{ label }}</button>',
        },
        ComboBox: {
          name: 'ComboBox',
          props: ['options', 'modelValue'],
          template:
            '<select><option v-for="option in options" :key="option.value" :value="option.value">{{ option.label }}</option></select>',
        },
      },
    },
  });
  wrappers.push(wrapper);
  return wrapper;
};

beforeEach(() => {
  user.value = { id: 7, accounts: [first] };
  window.history.replaceState({}, '', `/app#shopify_link=${'a'.repeat(64)}`);
  captureShopifyInstallation();
  vi.stubGlobal('axios', { get: vi.fn(), post: vi.fn() });
  axios.get.mockResolvedValue({ data: { csrf_token: 'csrf' } });
  axios.post.mockResolvedValue({
    data: { shop: 'store.myshopify.com', account: first },
  });
});

afterEach(() => {
  wrappers.splice(0).forEach(wrapper => wrapper.unmount());
  clearShopifyInstallation();
  vi.unstubAllGlobals();
});

it('preselects a sole administrator account and connects in one confirmation', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.find('select').exists()).toBe(false);
  expect(wrapper.get('section').text()).toContain(
    'store.myshopify.com → First'
  );
  expect(wrapper.text()).not.toContain('.REVIEW');
  axios.post.mockResolvedValueOnce({ data: { connected: true } });
  await wrapper.get('section button').trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/1/integrations/shopify/link',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
  expect(wrapper.get('[role="status"]').text()).toContain('.SUCCESS');
  expect(wrapper.text()).toContain('.RETURN_TO_SHOPIFY');
});

it('asks for a choice when several administrator accounts are available', async () => {
  user.value.accounts = [
    first,
    second,
    { ...first, id: 5, role: 'agent' },
    { ...first, id: 6, status: 'suspended' },
  ];
  const wrapper = mountInstallation();
  await flushPromises();
  expect(axios.post).not.toHaveBeenCalled();
  expect(wrapper.findAll('option').map(option => option.text())).toEqual([
    'First',
    'Second',
  ]);
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: second },
  });
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 4);
  await flushPromises();
  expect(wrapper.get('section').text()).toContain(
    'store.myshopify.com → Second'
  );
  expect(axios.post).toHaveBeenCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link_preview',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' }, signal: expect.any(AbortSignal) }
  );
});

it('cancels stale previews when the chosen account changes', async () => {
  user.value.accounts = [first, second];
  let resolveFirst;
  axios.post.mockImplementationOnce(
    () =>
      new Promise(resolve => {
        resolveFirst = resolve;
      })
  );
  const wrapper = mountInstallation();
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 1);
  await flushPromises();
  const firstSignal = axios.post.mock.calls[0][2].signal;
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: second },
  });
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 4);
  await flushPromises();
  resolveFirst({ data: { shop: 'store.myshopify.com', account: first } });
  await flushPromises();
  expect(firstSignal.aborted).toBe(true);
  expect(wrapper.get('section').text()).toContain(
    'store.myshopify.com → Second'
  );
});

it('does not offer confirmation without administrator access', async () => {
  user.value.accounts = [{ ...first, role: 'agent' }];
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.text()).toContain('.NO_ACCOUNTS');
  expect(wrapper.find('section').exists()).toBe(false);
  expect(axios.post).not.toHaveBeenCalled();
});

it('does not confirm a mismatched preview', async () => {
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: second },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.ERROR');
  expect(wrapper.find('section').exists()).toBe(false);
});

it('removes confirmation when the signed-in administrator changes', async () => {
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.find('section').exists()).toBe(true);
  user.value = { id: 8, accounts: [] };
  await flushPromises();
  expect(wrapper.find('section').exists()).toBe(false);
});

it('asks to replace an active store and sends the confirmation', async () => {
  axios.post.mockResolvedValueOnce({
    data: {
      shop: 'new.myshopify.com',
      account: first,
      replaces: 'old.myshopify.com',
    },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('section').text()).toContain('.CONFIRM_REPLACE');
  axios.post.mockResolvedValueOnce({ data: { shop: 'new.myshopify.com' } });
  await wrapper.get('section button').trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/1/integrations/shopify/link',
    { nonce: 'a'.repeat(64), replace: true },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
});

it('shows the exact reason and hides retry when trying again cannot help', async () => {
  axios.post.mockRejectedValueOnce({
    response: { data: { code: 'shop_in_use' } },
  });
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.ERRORS.SHOP_IN_USE');
  expect(wrapper.text()).not.toContain('.RETRY');
});

it('keeps retry for unknown failures', async () => {
  axios.post.mockRejectedValueOnce(new Error('network'));
  const wrapper = mountInstallation();
  await flushPromises();
  expect(wrapper.get('[role="alert"]').text()).toContain('.LINK.ERROR');
  expect(wrapper.text()).toContain('.RETRY');
});

it('offers a way back to the Shopify admin after connecting', async () => {
  const assign = vi.fn();
  vi.stubGlobal('location', { ...window.location, assign });
  const wrapper = mountInstallation();
  await flushPromises();
  axios.post.mockResolvedValueOnce({ data: { shop: 'store.myshopify.com' } });
  await wrapper.get('section button').trigger('click');
  await flushPromises();
  const back = wrapper
    .findAll('button')
    .find(button => button.text().includes('.BACK_TO_SHOPIFY'));
  await back.trigger('click');
  expect(assign).toHaveBeenCalledWith('https://store.myshopify.com/admin/apps');
});
