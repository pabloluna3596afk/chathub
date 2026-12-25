/* global axios */
import {
  captureShopifyInstallation,
  clearShopifyInstallation,
  hasShopifyInstallation,
  pendingShopifyLocale,
  readPendingShopifyInstallation,
  previewShopifyInstallation,
  completeShopifyInstallation,
} from '../useShopifyInstallation';
import { SESSION_STORAGE_KEYS } from 'dashboard/constants/sessionStorage';
import SessionStorage from 'shared/helpers/sessionStorage';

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

it('restores the attempt after same-tab login and a dashboard reload', async () => {
  captureShopifyInstallation();
  expect(window.location.hash).toBe('');
  vi.resetModules();
  const restored = await import('../useShopifyInstallation');
  expect(restored.hasShopifyInstallation.value).toBe(false);
  restored.captureShopifyInstallation();
  expect(restored.hasShopifyInstallation.value).toBe(true);
  restored.clearShopifyInstallation();
  expect(
    SessionStorage.get(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION)
  ).toBeNull();
});

it('does not restore an expired attempt or extend its lifetime on reload', () => {
  captureShopifyInstallation();
  const saved = SessionStorage.get(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION);
  captureShopifyInstallation();
  expect(SessionStorage.get(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION)).toEqual(
    saved
  );
  SessionStorage.set(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION, {
    ...saved,
    expiresAt: Date.now() - 1,
  });
  captureShopifyInstallation();
  expect(hasShopifyInstallation.value).toBe(false);
  expect(
    SessionStorage.get(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION)
  ).toBeNull();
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
    { headers: { 'X-CSRF-Token': 'csrf' }, signal: undefined }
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

it('restores the attempt in another tab after confirming a new account by e-mail', () => {
  captureShopifyInstallation();
  SessionStorage.remove(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION);
  window.history.replaceState({}, '', '/app');
  captureShopifyInstallation();
  expect(hasShopifyInstallation.value).toBe(true);
  clearShopifyInstallation();
  captureShopifyInstallation();
  expect(hasShopifyInstallation.value).toBe(false);
});

it('[fila 13] conserva el idioma de Shopify y lo quita de la dirección', () => {
  window.history.replaceState(
    {},
    '',
    `/app#shopify_link=${nonce}&shopify_locale=pt_BR`
  );
  captureShopifyInstallation();
  expect(pendingShopifyLocale.value).toBe('pt_BR');
  expect(window.location.hash).toBe('');
  expect(readPendingShopifyInstallation()).toEqual({
    pending: true,
    locale: 'pt_BR',
  });
  // survives a reload at any page
  captureShopifyInstallation();
  expect(pendingShopifyLocale.value).toBe('pt_BR');
});

it('ignora un idioma con formato raro y lo limpia al terminar', () => {
  window.history.replaceState(
    {},
    '',
    `/app#shopify_link=${nonce}&shopify_locale=%3Cscript%3E`
  );
  captureShopifyInstallation();
  expect(pendingShopifyLocale.value).toBe('');
  expect(readPendingShopifyInstallation()).toEqual({
    pending: true,
    locale: '',
  });
  clearShopifyInstallation();
  expect(readPendingShopifyInstallation()).toEqual({
    pending: false,
    locale: '',
  });
});
