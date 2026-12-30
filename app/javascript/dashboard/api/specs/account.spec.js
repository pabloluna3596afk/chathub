import accountAPI from '../account';
import ApiClient from '../ApiClient';

describe('#accountAPI', () => {
  it('creates correct instance', () => {
    expect(accountAPI).toBeInstanceOf(ApiClient);
    expect(accountAPI).toHaveProperty('get');
    expect(accountAPI).toHaveProperty('show');
    expect(accountAPI).toHaveProperty('create');
    expect(accountAPI).toHaveProperty('update');
    expect(accountAPI).toHaveProperty('delete');
    expect(accountAPI).toHaveProperty('createAccount');
  });

  describe('API calls', () => {
    const originalAxios = window.axios;
    const axiosMock = {
      post: vi.fn(() => Promise.resolve()),
      get: vi.fn(() => Promise.resolve()),
      patch: vi.fn(() => Promise.resolve()),
      delete: vi.fn(() => Promise.resolve()),
    };

    beforeEach(() => {
      window.axios = axiosMock;
    });

    afterEach(() => {
      window.axios = originalAxios;
    });

    it('#createAccount', () => {
      accountAPI.createAccount({
        name: 'Chatwoot',
      });
      expect(axiosMock.post).toHaveBeenCalledWith('/api/v1/accounts', {
        name: 'Chatwoot',
        timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
      });
    });

    it('revalidates HTTP cache entries when reading cache keys', async () => {
      axiosMock.get.mockResolvedValueOnce({
        data: { cache_keys: { label: 'current-revision' } },
      });

      expect(await accountAPI.getCacheKeys()).toEqual({
        label: 'current-revision',
      });
      expect(axiosMock.get).toHaveBeenCalledWith(
        `/api/v1/accounts/${accountAPI.accountIdFromRoute}/cache_keys`,
        { headers: { 'Cache-Control': 'no-cache' } }
      );
    });
  });
});
