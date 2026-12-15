import SessionStorage from '../shared/helpers/sessionStorage';

const STATUS_CACHE_KEY = 'shopify:connection-status:v1';

export function clearConnectionStatus() {
  try {
    SessionStorage.remove(STATUS_CACHE_KEY);
  } catch {
    // Storage can be disabled in an embedded browser; requests still authenticate normally.
  }
}

export async function connectionStatus(fetchStatus, useCached) {
  const token = await window.shopify.idToken();
  // Claims only partition presentation state. The server authenticates every private request.
  const { aud, dest, sub, sid } = JSON.parse(
    atob(token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))
  );
  const identity = JSON.stringify([aud, dest, sub, sid]);
  let cached;
  try {
    cached = SessionStorage.get(STATUS_CACHE_KEY);
  } catch {
    // Without storage, obtain the state from the authenticated endpoint instead.
  }
  if (useCached && cached?.identity === identity) return cached.status;

  const status = await fetchStatus(token);
  try {
    SessionStorage.set(STATUS_CACHE_KEY, { identity, status });
  } catch {
    // A full storage quota must not prevent using the app.
  }
  return status;
}
