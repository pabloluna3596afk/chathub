/* global axios */
import ApiClient from './ApiClient';

class OpportunityLostReasonsAPI extends ApiClient {
  constructor() {
    super('opportunity_lost_reasons', { accountScoped: true });
  }

  list(params = {}, options = {}) {
    return axios.get(this.url, { params, signal: options.signal });
  }
}

export default new OpportunityLostReasonsAPI();
