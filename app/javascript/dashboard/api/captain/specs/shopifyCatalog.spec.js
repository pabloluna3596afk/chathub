import api from '../shopifyCatalog';

describe('Shopify catalog API', () => {
  beforeEach(() => {
    vi.stubGlobal('axios', { get: vi.fn(), post: vi.fn(), patch: vi.fn() });
    window.history.replaceState(
      {},
      '',
      '/app/accounts/12/captain/3/settings/shopify-catalog'
    );
  });
  afterEach(() => vi.unstubAllGlobals());

  it('scopes settings to the account and assistant with cancellation', () => {
    const signal = new AbortController().signal;
    api.getCatalog(3, { signal });
    expect(window.axios.get).toHaveBeenCalledWith(
      '/api/v1/accounts/12/captain/assistants/3/shopify_catalog',
      { signal }
    );
  });

  it('sends only the documented settings body', () => {
    api.updateCatalog(3, { enabled: false, source: 'synced' });
    expect(window.axios.patch).toHaveBeenCalledWith(
      '/api/v1/accounts/12/captain/assistants/3/shopify_catalog',
      { enabled: false, source: 'synced' },
      { signal: undefined }
    );
  });

  it('searches with a query string, without overriding the saved source', () => {
    api.search(3, 'CAM-A-M');
    expect(window.axios.post).toHaveBeenCalledWith(
      '/api/v1/accounts/12/captain/assistants/3/shopify_catalog/search',
      { query: 'CAM-A-M' },
      { signal: undefined }
    );
  });

  it('requests asynchronous sync', () => {
    api.sync(3);
    expect(window.axios.post).toHaveBeenCalledWith(
      '/api/v1/accounts/12/captain/assistants/3/shopify_catalog/sync',
      {},
      { signal: undefined }
    );
  });
});
