/* global axios */

import ApiClient from '../ApiClient';

class ShopifyAPI extends ApiClient {
  constructor() {
    super('integrations/shopify', { accountScoped: true });
  }

  getOrders(contactId, { customerId, signal } = {}) {
    return axios.get(`${this.url}/orders`, {
      params: { contact_id: contactId, customer_id: customerId },
      signal,
    });
  }
}

export default new ShopifyAPI();
