/* global axios */
import { computed, ref } from 'vue';

const nonce = ref('');
export const hasShopifyInstallation = computed(() => Boolean(nonce.value));

export function captureShopifyInstallation() {
  const fragment = new URLSearchParams(window.location.hash.slice(1));
  if (!fragment.has('shopify_link')) return;

  const value = fragment.get('shopify_link');
  nonce.value = /^[a-f0-9]{64}$/.test(value) ? value : '';
  fragment.delete('shopify_link');
  const hash = fragment.toString();
  window.history.replaceState(
    window.history.state,
    '',
    `${window.location.pathname}${window.location.search}${hash ? `#${hash}` : ''}`
  );
}

export function clearShopifyInstallation() {
  nonce.value = '';
}

const endpoint = accountId =>
  `/api/v1/accounts/${accountId}/integrations/shopify`;

export async function previewShopifyInstallation(accountId) {
  const { data: session } = await axios.get(
    `${endpoint(accountId)}/link_session`
  );
  const { data } = await axios.post(
    `${endpoint(accountId)}/link_preview`,
    { nonce: nonce.value },
    { headers: { 'X-CSRF-Token': session.csrf_token } }
  );
  return data;
}

export async function completeShopifyInstallation(accountId) {
  const { data: session } = await axios.get(
    `${endpoint(accountId)}/link_session`
  );
  const response = await axios.post(
    `${endpoint(accountId)}/link`,
    { nonce: nonce.value },
    { headers: { 'X-CSRF-Token': session.csrf_token } }
  );
  clearShopifyInstallation();
  return response.data;
}
