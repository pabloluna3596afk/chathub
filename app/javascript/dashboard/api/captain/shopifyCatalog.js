/* global axios */
import ApiClient from '../ApiClient';

class ShopifyCatalogAPI extends ApiClient {
  constructor() {
    super('captain/assistants', { accountScoped: true });
  }

  getCatalog(assistantId, { signal } = {}) {
    return axios.get(`${this.url}/${assistantId}/shopify_catalog`, { signal });
  }

  updateCatalog(assistantId, settings, { signal } = {}) {
    return axios.patch(`${this.url}/${assistantId}/shopify_catalog`, settings, {
      signal,
    });
  }

  search(assistantId, query, { signal } = {}) {
    return axios.post(
      `${this.url}/${assistantId}/shopify_catalog/search`,
      { query },
      { signal }
    );
  }

  sync(assistantId, { signal } = {}) {
    return axios.post(
      `${this.url}/${assistantId}/shopify_catalog/sync`,
      {},
      { signal }
    );
  }
}

export default new ShopifyCatalogAPI();
