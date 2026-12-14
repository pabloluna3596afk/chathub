/* global axios */
import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import ShopifyInstallation from '../ShopifyInstallation.vue';
import {
  captureShopifyInstallation,
  clearShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

const user = ref({ id: null, accounts: [] });
const dispatch = vi.fn();
const replace = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => user,
  useStore: () => ({ dispatch }),
}));
vi.mock('vue-router', () => ({ useRouter: () => ({ replace }) }));

const mountInstallation = () =>
  mount(ShopifyInstallation, {
    global: {
      stubs: {
        Button: {
          props: ['label', 'disabled'],
          template: '<button :disabled="disabled">{{ label }}</button>',
        },
        ComboBox: {
          name: 'ComboBox',
          props: ['options'],
          template:
            '<select><option v-for="option in options" :key="option.value" :value="option.value">{{ option.label }}</option></select>',
        },
      },
    },
  });

beforeEach(() => {
  user.value = { id: null, accounts: [] };
  window.history.replaceState({}, '', `/app#shopify_link=${'a'.repeat(64)}`);
  captureShopifyInstallation();
  vi.stubGlobal('axios', { get: vi.fn(), post: vi.fn() });
});

afterEach(() => {
  clearShopifyInstallation();
  vi.unstubAllGlobals();
});

it('keeps the link page open while login takes place in another tab', async () => {
  const wrapper = mountInstallation();
  expect(wrapper.get('a').attributes()).toMatchObject({
    href: '/app/login',
    target: '_blank',
  });
  dispatch.mockImplementation(async () => {
    user.value = {
      id: 7,
      accounts: [
        { id: 1, name: 'First', role: 'administrator', status: 'active' },
        { id: 4, name: 'Second', role: 'administrator', status: 'active' },
        { id: 5, name: 'Agent', role: 'agent', status: 'active' },
        {
          id: 6,
          name: 'Suspended',
          role: 'administrator',
          status: 'suspended',
        },
      ],
    };
  });
  await wrapper.get('button').trigger('click');
  await flushPromises();
  expect(dispatch).toHaveBeenCalledWith('setUser');
  expect(wrapper.findAll('option').map(option => option.text())).toEqual([
    'First',
    'Second',
  ]);
  expect(axios.post).not.toHaveBeenCalled();
});

it('reviews and confirms only the selected account', async () => {
  user.value = {
    id: 7,
    accounts: [
      { id: 1, name: 'First', role: 'administrator', status: 'active' },
      { id: 4, name: 'Second', role: 'administrator', status: 'active' },
    ],
  };
  axios.get.mockResolvedValue({ data: { csrf_token: 'csrf' } });
  axios.post.mockResolvedValueOnce({
    data: { shop: 'store.myshopify.com', account: { id: 4, name: 'Second' } },
  });
  const wrapper = mountInstallation();
  wrapper.findComponent({ name: 'ComboBox' }).vm.$emit('update:modelValue', 4);
  await flushPromises();
  await wrapper.get('button').trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link_preview',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
  axios.post.mockResolvedValueOnce({ data: { connected: true } });
  await wrapper.get('section button').trigger('click');
  await flushPromises();
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link',
    { nonce: 'a'.repeat(64) },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
  expect(wrapper.get('[role="status"]').text()).toContain('.SUCCESS');
});
