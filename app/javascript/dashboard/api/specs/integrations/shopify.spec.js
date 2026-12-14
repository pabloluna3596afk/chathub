/* global axios */
import ShopifyAPI from '../../integrations/shopify';

beforeEach(() => {
  window.history.replaceState({}, '', '/app/accounts/4/dashboard');
  vi.stubGlobal('axios', { get: vi.fn(), post: vi.fn() });
});

afterEach(() => {
  window.history.replaceState({}, '', '/');
  vi.unstubAllGlobals();
});

it('uses a read-only request when loading the saved selection', () => {
  ShopifyAPI.getOrders(12, { conversationId: 7 });
  expect(axios.get).toHaveBeenCalledWith(
    '/api/v1/accounts/4/integrations/shopify/orders',
    {
      params: { contact_id: 12, conversation_id: 7 },
      signal: undefined,
    }
  );
  expect(axios.post).not.toHaveBeenCalled();
});

it('posts an explicit selection with cancellation support', () => {
  const signal = new AbortController().signal;
  ShopifyAPI.getOrders(12, {
    conversationId: 7,
    customerId: 'gid://shopify/Customer/123',
    signal,
  });
  expect(axios.post).toHaveBeenCalledWith(
    '/api/v1/accounts/4/integrations/shopify/orders',
    {
      contact_id: 12,
      customer_id: 'gid://shopify/Customer/123',
      conversation_id: 7,
    },
    { signal }
  );
});
