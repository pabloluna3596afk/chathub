/* global axios */

import ApiClient from '../ApiClient';

class ShopifyAPI extends ApiClient {
  constructor() {
    super('integrations/shopify', { accountScoped: true });
  }

  getOrders(contactId, { customerId, signal } = {}) {
    if (customerId !== undefined) {
      return axios.post(
        `${this.url}/orders`,
        { contact_id: contactId, customer_id: customerId },
        { signal }
      );
    }
    return axios.get(`${this.url}/orders`, {
      params: { contact_id: contactId },
      signal,
    });
  }
}

export default new ShopifyAPI();
