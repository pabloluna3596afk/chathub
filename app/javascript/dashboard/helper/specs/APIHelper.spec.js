import Cookies from 'js-cookie';
import APIHelper from '../APIHelper';
import * as api from '../../store/utils/api';
import { consumeReturnPath } from '../returnToHelper';

const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve, 0);
  });

const build = ({ validateStatus }) => {
  let onError;
  const get = vi.fn(() =>
    validateStatus === 200
      ? Promise.resolve({ data: {} })
      : Promise.reject(
          Object.assign(new Error('x'), {
            response: { status: validateStatus },
          })
        )
  );
  const wootApi = {
    defaults: { headers: { common: {} } },
    interceptors: {
      request: { use: vi.fn() },
      response: {
        use: vi.fn((_ok, fail) => {
          onError = fail;
        }),
      },
    },
    get,
  };
  APIHelper({ create: () => wootApi });
  return { get, fail: error => onError(error).catch(() => {}) };
};

describe('session expired while using the app', () => {
  beforeEach(() => {
    window.localStorage.clear();
    window.history.pushState({}, '', '/app/accounts/2/settings/macros/4');
    vi.spyOn(Cookies, 'get').mockReturnValue('{}');
    vi.spyOn(api, 'clearCookiesOnLogout').mockImplementation(() => {});
  });
  afterEach(() => vi.restoreAllMocks());

  it('saves the page and signs out when the session is really gone', async () => {
    const { fail, get } = build({ validateStatus: 401 });
    await fail({ response: { status: 401 }, config: { url: 'api/v1/x' } });
    await flush();
    expect(get).toHaveBeenCalledTimes(1);
    expect(api.clearCookiesOnLogout).toHaveBeenCalledTimes(1);
    expect(consumeReturnPath({ accounts: [{ id: 2 }] })).toBe(
      '/app/accounts/2/settings/macros/4'
    );
  });

  it('does nothing when only an outside token failed', async () => {
    const { fail } = build({ validateStatus: 200 });
    await fail({ response: { status: 401 }, config: { url: 'api/v1/x' } });
    await flush();
    expect(api.clearCookiesOnLogout).not.toHaveBeenCalled();
    expect(consumeReturnPath({ accounts: [{ id: 2 }] })).toBe('');
  });

  it('ignores other errors and the auth calls themselves', async () => {
    const { fail, get } = build({ validateStatus: 401 });
    await fail({ response: { status: 403 }, config: { url: 'api/v1/x' } });
    await fail({ response: { status: 401 }, config: { url: 'auth/sign_in' } });
    await flush();
    expect(get).not.toHaveBeenCalled();
  });
});
