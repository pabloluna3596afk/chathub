import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';

export const RETURN_TO_TTL = 30 * 60 * 1000;

const APP_PREFIX = '/app/';
// Pages that only make sense before signing in; sending someone back to
// them would loop.
const AUTH_PAGES = /^\/app\/(login|auth)(\/|\?|#|$)/;
const ACCOUNT_PATH = /^\/app\/accounts\/(\d+)(\/|\?|#|$)/;
const SHOPIFY_LINK = /^\/app\/shopify-link(\/|\?|#|$)/;

// Returns a clean "/app/..." path (query and hash included) or ''.
export const sanitizeReturnPath = raw => {
  if (typeof raw !== 'string' || raw.length > 2048) return '';
  // eslint-disable-next-line no-control-regex
  if (/[\u0000-\u001f\u007f\\]/.test(raw)) return '';
  if (!raw.startsWith(APP_PREFIX) || raw.startsWith('//')) return '';
  let url;
  try {
    url = new URL(raw, 'https://return.invalid');
  } catch (e) {
    return '';
  }
  if (url.origin !== 'https://return.invalid') return '';
  const path = `${url.pathname}${url.search}${url.hash}`;
  if (!path.startsWith(APP_PREFIX) || url.pathname.includes('//')) return '';
  if (AUTH_PAGES.test(path) || SHOPIFY_LINK.test(path)) return '';
  return path;
};

export const clearReturnPath = () => {
  try {
    window.localStorage.removeItem(LOCAL_STORAGE_KEYS.RETURN_TO);
    window.localStorage.removeItem(`${LOCAL_STORAGE_KEYS.RETURN_TO}:ts`);
  } catch (e) {
    // Storage can be blocked; nothing to clean then.
  }
};

export const saveReturnPath = raw => {
  const path = sanitizeReturnPath(raw);
  if (!path) {
    clearReturnPath();
    return false;
  }
  try {
    LocalStorage.set(LOCAL_STORAGE_KEYS.RETURN_TO, {
      path,
      expiresAt: Date.now() + RETURN_TO_TTL,
    });
  } catch (e) {
    return false;
  }
  return true;
};

export const saveCurrentLocationAsReturnPath = () =>
  saveReturnPath(
    `${window.location.pathname}${window.location.search}${window.location.hash}`
  );

// One use only: the stored value is always removed. Returns a path the user
// may open, or '' (they then land on their usual start page).
export const consumeReturnPath = user => {
  let saved = null;
  try {
    saved = LocalStorage.get(LOCAL_STORAGE_KEYS.RETURN_TO);
  } catch (e) {
    saved = null;
  }
  clearReturnPath();
  if (!saved || typeof saved !== 'object') return '';
  if (!(saved.expiresAt > Date.now())) return '';
  const path = sanitizeReturnPath(saved.path);
  if (!path) return '';
  const account = path.match(ACCOUNT_PATH);
  if (account) {
    const accounts = user?.accounts || [];
    if (!accounts.some(item => Number(item.id) === Number(account[1]))) {
      return '';
    }
  }
  return path;
};
