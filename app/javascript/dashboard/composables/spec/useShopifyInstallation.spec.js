/* global axios */
import {
  captureShopifyInstallation,
  clearShopifyInstallation,
  hasShopifyInstallation,
  previewShopifyInstallation,
  completeShopifyInstallation,
} from '../useShopifyInstallation';

const nonce = 'a'.repeat(64);

beforeEach(() => {
  clearShopifyInstallation();
  window.history.replaceState({}, '', `/app#shopify_link=${nonce}`);
  vi.stubGlobal('axios', { get: vi.fn(), post: vi.fn() });
});

afterEach(() => {
  clearShopifyInstallation();
  vi.unstubAllGlobals();
});

it('captures the authorization in memory and removes it from the URL', () => {
  captureShopifyInstallation();
  expect(hasShopifyInstallation.value).toBe(true);
  expect(window.location.hash).toBe('');
  captureShopifyInstallation();
  expect(hasShopifyInstallation.value).toBe(true);
});

it('rejects a malformed authorization', () => {
  window.history.replaceState({}, '', '/app#shopify_link=invalid');
  captureShopifyInstallation();
  expect(hasShopifyInstallation.value).toBe(false);
});

it('previews different accounts without consuming the pending authorization', async () => {
  captureShopifyInstallation();
  axios.get.mockResolvedValue({ data: { csrf_token: 'csrf' } });
  axios.post.mockResolvedValue({ data: { shop: 'store.myshopify.com' } });
  await previewShopifyInstallation(1);
  await previewShopifyInstallation(4);
  expect(axios.post).toHaveBeenLastCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link_preview',
    { nonce },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
  expect(hasShopifyInstallation.value).toBe(true);
});

it('confirms the chosen account with a fresh CSRF token and clears the authorization', async () => {
  captureShopifyInstallation();
  axios.get.mockResolvedValue({ data: { csrf_token: 'csrf' } });
  axios.post.mockResolvedValue({ data: { connected: true } });
  expect(await completeShopifyInstallation(4)).toEqual({ connected: true });
  expect(axios.post).toHaveBeenCalledWith(
    '/api/v1/accounts/4/integrations/shopify/link',
    { nonce },
    { headers: { 'X-CSRF-Token': 'csrf' } }
  );
  expect(hasShopifyInstallation.value).toBe(false);
});

it('keeps the authorization available after a rejected confirmation', async () => {
  captureShopifyInstallation();
  axios.get.mockResolvedValue({ data: { csrf_token: 'csrf' } });
  axios.post.mockRejectedValue(new Error('rejected'));
  await expect(completeShopifyInstallation(4)).rejects.toThrow('rejected');
  expect(hasShopifyInstallation.value).toBe(true);
});
