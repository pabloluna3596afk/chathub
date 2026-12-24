import Cookies from 'js-cookie';
import { differenceInDays } from 'date-fns';
import Auth from '../api/auth';
import { clearCookiesOnLogout, getHeaderExpiry } from '../store/utils/api';
import { saveCurrentLocationAsReturnPath } from './returnToHelper';

const parseErrorCode = error => Promise.reject(error);
const SESSION_CHECK_URL = '/auth/validate_token';
let sessionCheck = null;

export default axios => {
  const { apiHost = '' } = window.chatwootConfig || {};
  const wootApi = axios.create({ baseURL: `${apiHost}/` });

  const syncAuthHeaders = () => {
    if (!Auth.hasAuthCookie()) return;

    const {
      'access-token': accessToken,
      'token-type': tokenType,
      client,
      expiry,
      uid,
    } = Auth.getAuthData();
    Object.assign(wootApi.defaults.headers.common, {
      'access-token': accessToken,
      'token-type': tokenType,
      client,
      expiry,
      uid,
    });
  };

  syncAuthHeaders();

  wootApi.interceptors.request.use(config => {
    syncAuthHeaders();
    return config;
  });

  wootApi.interceptors.response.use(
    response => {
      if (response.headers?.['access-token']) {
        const expiryDate = getHeaderExpiry(response);
        Cookies.set('cw_d_session_info', JSON.stringify(response.headers), {
          expires: differenceInDays(expiryDate, new Date()),
        });
        syncAuthHeaders();
      }
      return response;
    },
    error => {
      // A 401 can also come from a third-party token (Shopify, Google...), so
      // only leave when the session itself is confirmed expired.
      const { status } = error?.response || {};
      const url = error?.config?.url || '';
      if (status === 401 && Auth.hasAuthCookie() && !url.includes('auth/')) {
        sessionCheck ||= wootApi
          .get(SESSION_CHECK_URL)
          .then(() => false)
          .catch(checkError => checkError?.response?.status === 401)
          .then(expired => {
            if (expired) {
              saveCurrentLocationAsReturnPath();
              clearCookiesOnLogout();
            }
            sessionCheck = null;
          });
      }
      return parseErrorCode(error);
    }
  );
  return wootApi;
};
