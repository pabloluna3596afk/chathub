import { createStore } from 'vuex';
import shopifyOrders, { CACHE_TTL, contactIdentity } from '../shopifyOrders';
import shopifyOrdersPlugin from '../../shopifyOrdersPlugin';
import ShopifyAPI from 'dashboard/api/integrations/shopify';
import { emitter } from 'shared/helpers/mitt';
import {
  CHATWOOT_RESET,
  CHATWOOT_SET_USER,
} from 'dashboard/constants/appEvents';
import { initializeChatwootEvents } from 'dashboard/helper/scriptHelpers';

vi.mock('dashboard/api/integrations/shopify', () => ({
  default: { getOrders: vi.fn() },
}));

let store;
let context;
let signal;

beforeEach(() => {
  store = createStore({
    state: {
      route: { params: { accountId: 1 } },
      userId: 1,
      hook: { id: 1, reference_id: 'demo.myshopify.com', status: 'enabled' },
      contact: { email: 'shopper@example.test' },
      featureEnabled: true,
      currentUser: {
        accounts: [
          { id: 1, role: 'agent', permissions: ['conversation_manage'] },
        ],
      },
    },
    getters: {
      getCurrentUserID: state => state.userId,
      getCurrentUser: state => state.currentUser,
      'accounts/isFeatureEnabledonAccount': state => () => state.featureEnabled,
      'integrations/getIntegration': state => () => ({
        hooks: state.hook ? [state.hook] : [],
      }),
      'contacts/getContact': state => () => state.contact,
    },
    modules: { shopifyOrders },
    plugins: [shopifyOrdersPlugin],
  });
  initializeChatwootEvents(() => store.commit('shopifyOrders/clear'));
  context = {
    accountId: 1,
    contactId: 1,
    conversationId: 1,
    shop: '1:demo.myshopify.com',
    identity: contactIdentity(store.state.contact),
  };
  signal = new AbortController().signal;
  ShopifyAPI.getOrders.mockResolvedValue({
    data: { orders: [{ id: 10 }], customer_id: 'gid://shopify/Customer/1' },
  });
});

afterEach(() => {
  vi.restoreAllMocks();
  emitter.off(CHATWOOT_RESET);
  emitter.off(CHATWOOT_SET_USER);
});

it('keeps successful orders in Vuex with a short expiry and an isolated scope', async () => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  const get = store.getters['shopifyOrders/getOrders'];
  expect(get(context).orders).toEqual([{ id: 10 }]);
  expect(get({ ...context, accountId: 2 })).toBeNull();
  expect(get({ ...context, contactId: 2 })).toBeNull();
  expect(get({ ...context, shop: '2:other.myshopify.com' })).toBeNull();
  const now = Date.now();
  vi.spyOn(Date, 'now').mockReturnValue(now + CACHE_TTL);
  expect(get(context)).toBeNull();
  await store.dispatch('shopifyOrders/prune');
  expect(store.state.shopifyOrders.records).toEqual({});
});

it('does not reuse an authorization from another conversation with the same contact', async () => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  expect(
    store.getters['shopifyOrders/getOrders']({ ...context, conversationId: 2 })
  ).toBeNull();
});

it('clears memory when the feature is withdrawn and skips the provider', async () => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  store.state.featureEnabled = false;
  expect(store.state.shopifyOrders.records).toEqual({});
  ShopifyAPI.getOrders.mockClear();
  await store.dispatch('shopifyOrders/get', { context, signal });
  expect(ShopifyAPI.getOrders).not.toHaveBeenCalled();
});

it('invalidates cached authorization when role permissions change', async () => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  store.state.currentUser.accounts[0].permissions = [
    'conversation_participating_manage',
  ];
  expect(store.state.shopifyOrders.records).toEqual({});
});

it('keeps the last successful result when a refresh fails', async () => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  ShopifyAPI.getOrders.mockRejectedValueOnce({ response: { status: 503 } });
  expect(
    await store.dispatch('shopifyOrders/get', { context, signal })
  ).toEqual({
    error: true,
    customers: [],
  });
  expect(store.getters['shopifyOrders/getOrders'](context).orders).toEqual([
    { id: 10 },
  ]);
});

it.each([401, 403, 404])('clears cached data on status %s', async status => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  ShopifyAPI.getOrders.mockRejectedValueOnce({ response: { status } });
  await store.dispatch('shopifyOrders/get', { context, signal });
  expect(store.getters['shopifyOrders/getOrders'](context)).toBeNull();
});

it.each(['account', 'user', 'disconnect', 'shop', 'installation', 'logout'])(
  'clears memory on %s and rejects a late response',
  async change => {
    await store.dispatch('shopifyOrders/get', { context, signal });
    let resolve;
    ShopifyAPI.getOrders.mockImplementationOnce(
      () =>
        new Promise(done => {
          resolve = done;
        })
    );
    const pending = store.dispatch('shopifyOrders/get', { context, signal });
    if (change === 'account') store.state.route.params.accountId = 2;
    if (change === 'user') store.state.userId = null;
    if (change === 'disconnect') store.state.hook = null;
    if (change === 'shop')
      store.state.hook.reference_id = 'other.myshopify.com';
    if (change === 'installation') store.state.hook.id = 2;
    if (change === 'logout') emitter.emit(CHATWOOT_RESET);
    resolve({ data: { orders: [{ id: 11 }] } });
    await pending;
    expect(store.state.shopifyOrders.records).toEqual({});
  }
);

it('discards an older response after a newer request succeeds', async () => {
  let resolve;
  ShopifyAPI.getOrders.mockImplementationOnce(
    () =>
      new Promise(done => {
        resolve = done;
      })
  );
  const pending = store.dispatch('shopifyOrders/get', { context, signal });
  await store.dispatch('shopifyOrders/get', { context, signal });
  resolve({ data: { orders: [{ id: 9 }] } });
  await pending;
  expect(store.getters['shopifyOrders/getOrders'](context).orders).toEqual([
    { id: 10 },
  ]);
});

it('removes previous orders before selecting another customer even if the request fails', async () => {
  await store.dispatch('shopifyOrders/get', { context, signal });
  ShopifyAPI.getOrders.mockRejectedValueOnce(new Error('Unavailable'));
  await store.dispatch('shopifyOrders/get', {
    context,
    signal,
    customerId: 'gid://shopify/Customer/2',
  });
  expect(store.getters['shopifyOrders/getOrders'](context)).toBeNull();
});

it.each(['email', 'phone_number', 'selection'])(
  'invalidates the cache when the contact changes %s',
  async field => {
    await store.dispatch('shopifyOrders/get', { context, signal });
    if (field === 'selection') {
      store.state.contact.additional_attributes = {
        shopify_customer: { id: 'gid://shopify/Customer/2' },
      };
    } else store.state.contact[field] = 'changed';
    await store.dispatch('shopifyOrders/prune');
    expect(store.state.shopifyOrders.records).toEqual({});
  }
);
