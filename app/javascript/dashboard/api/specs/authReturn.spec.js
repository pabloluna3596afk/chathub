import Auth from '../auth';
import * as api from '../../store/utils/api';
import { saveReturnPath, consumeReturnPath } from '../../helper/returnToHelper';

describe('signing out on purpose', () => {
  it('forgets the page to come back to', async () => {
    window.localStorage.clear();
    saveReturnPath('/app/accounts/1/dashboard');
    vi.spyOn(api, 'clearCookiesOnLogout').mockImplementation(() => {});
    vi.spyOn(api, 'deleteIndexedDBOnLogout').mockImplementation(() => {});
    global.axios = { delete: vi.fn(() => Promise.resolve({})) };
    await Auth.logout();
    expect(consumeReturnPath({ accounts: [{ id: 1 }] })).toBe('');
  });
});
