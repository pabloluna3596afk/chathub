/* global axios */

import ApiClient from '../ApiClient';

class ShopifyAPI extends ApiClient {
  constructor() {
    super('integrations/shopify', { accountScoped: true });
  }

  getOrders(contactId, { customerId, conversationId, signal } = {}) {
    if (customerId !== undefined) {
      return axios.post(
        `${this.url}/orders`,
        {
          contact_id: contactId,
          customer_id: customerId,
          conversation_id: conversationId,
        },
        { signal }
      );
    }
    return axios.get(`${this.url}/orders`, {
      params: { contact_id: contactId, conversation_id: conversationId },
      signal,
    });
  }
}

export default new ShopifyAPI();
