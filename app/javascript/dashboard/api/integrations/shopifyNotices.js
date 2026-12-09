/* global axios */
import ApiClient from '../ApiClient';

class ShopifyNoticesAPI extends ApiClient {
  constructor() {
    super('integrations/shopify_notices', { accountScoped: true });
  }

  save(config) {
    return axios.patch(this.url, { config });
  }

  deliveries() {
    return axios.get(`${this.url}/deliveries`);
  }

  consent(consent) {
    return axios.patch(`${this.url}/consent`, { consent });
  }

  test(test) {
    return axios.post(`${this.url}/test`, { test });
  }

  exportUrl(exportId) {
    return `${this.url}/export?export_id=${exportId}`;
  }
}

export default new ShopifyNoticesAPI();
