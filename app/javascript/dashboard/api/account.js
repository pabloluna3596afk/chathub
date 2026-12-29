/* global axios */
import ApiClient from './ApiClient';

class AccountAPI extends ApiClient {
  constructor() {
    super('', { accountScoped: true });
  }

  get(accountId) {
    return accountId
      ? axios.get(`${this.apiVersion}/accounts/${accountId}`)
      : super.get();
  }

  createAccount(data) {
    return axios.post(`${this.apiVersion}/accounts`, {
      ...data,
      timezone: Intl.DateTimeFormat().resolvedOptions().timeZone,
    });
  }

  async getCacheKeys() {
    const response = await axios.get(
      `/api/v1/accounts/${this.accountIdFromRoute}/cache_keys`,
      { headers: { 'Cache-Control': 'no-cache' } }
    );
    return response.data.cache_keys;
  }
}

export default new AccountAPI();
