/* global axios */
import { computed, ref } from 'vue';
import SessionStorage from 'shared/helpers/sessionStorage';
import { SESSION_STORAGE_KEYS } from 'dashboard/constants/sessionStorage';

const nonce = ref('');
const INSTALLATION_TTL = 10 * 60 * 1000;
const NONCE_FORMAT = /^[a-f0-9]{64}$/;
// The attempt also lives in localStorage for its 10 minutes so that opening the
// confirmation e-mail of a new account in another tab does not lose it.
const readShared = () => {
  try {
    const saved = JSON.parse(
      window.localStorage.getItem(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION)
    );
    return saved?.expiresAt > Date.now() ? saved : null;
  } catch {
    return null;
  }
};
const writeShared = value => {
  try {
    window.localStorage.setItem(
      SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION,
      JSON.stringify(value)
    );
  } catch {
    // Storage can be blocked; the same-tab copy still works.
  }
};
const removeShared = () => {
  try {
    window.localStorage.removeItem(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION);
  } catch {
    // Nothing to remove.
  }
};
export const hasShopifyInstallation = computed(() => Boolean(nonce.value));

export function clearShopifyInstallation() {
  nonce.value = '';
  SessionStorage.remove(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION);
  removeShared();
}

export function captureShopifyInstallation() {
  const fragment = new URLSearchParams(window.location.hash.slice(1));
  if (!fragment.has('shopify_link')) {
    const saved =
      SessionStorage.get(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION) ||
      readShared();
    nonce.value =
      saved?.expiresAt > Date.now() && NONCE_FORMAT.test(saved?.nonce)
        ? saved.nonce
        : '';
    if (!nonce.value) clearShopifyInstallation();
    return;
  }

  const value = fragment.get('shopify_link');
  nonce.value = NONCE_FORMAT.test(value) ? value : '';
  if (nonce.value) {
    const saved = {
      nonce: nonce.value,
      expiresAt: Date.now() + INSTALLATION_TTL,
    };
    SessionStorage.set(SESSION_STORAGE_KEYS.SHOPIFY_INSTALLATION, saved);
    writeShared(saved);
  } else {
    clearShopifyInstallation();
  }
  fragment.delete('shopify_link');
  const hash = fragment.toString();
  window.history.replaceState(
    window.history.state,
    '',
    `${window.location.pathname}${window.location.search}${hash ? `#${hash}` : ''}`
  );
}

const endpoint = accountId =>
  `/api/v1/accounts/${accountId}/integrations/shopify`;

export async function previewShopifyInstallation(accountId, { signal } = {}) {
  const { data: session } = await axios.get(
    `${endpoint(accountId)}/link_session`,
    { signal }
  );
  const { data } = await axios.post(
    `${endpoint(accountId)}/link_preview`,
    { nonce: nonce.value },
    { headers: { 'X-CSRF-Token': session.csrf_token }, signal }
  );
  return data;
}

export async function completeShopifyInstallation(
  accountId,
  { replace = false } = {}
) {
  const { data: session } = await axios.get(
    `${endpoint(accountId)}/link_session`
  );
  const response = await axios.post(
    `${endpoint(accountId)}/link`,
    replace ? { nonce: nonce.value, replace: true } : { nonce: nonce.value },
    { headers: { 'X-CSRF-Token': session.csrf_token } }
  );
  clearShopifyInstallation();
  return response.data;
}
