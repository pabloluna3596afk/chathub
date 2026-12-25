/* global axios */
import ApiClient from '../ApiClient';

class CaptainUsageBreakdown extends ApiClient {
  constructor() {
    super('captain/usage_breakdown', { accountScoped: true });
  }

  getUsageBreakdown(params) {
    return params ? axios.get(this.url, { params }) : axios.get(this.url);
  }
}

export default new CaptainUsageBreakdown();
