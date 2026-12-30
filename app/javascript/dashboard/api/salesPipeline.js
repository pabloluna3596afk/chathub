/* global axios */
import ApiClient from './ApiClient';

class SalesPipelineAPI extends ApiClient {
  constructor() {
    super('sales_pipeline', { accountScoped: true });
  }

  get(options = {}) {
    return axios.get(this.url, { signal: options.signal });
  }

  update(payload) {
    return axios.patch(this.url, payload);
  }

  activate(payload) {
    return axios.post(`${this.url}/activate`, payload);
  }
}

export default new SalesPipelineAPI();
