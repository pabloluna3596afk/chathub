/* global axios */
import ApiClient from './ApiClient';

class SavedReportPanelsAPI extends ApiClient {
  constructor() {
    super('saved_report_panels', { accountScoped: true });
  }

  run(id, params = {}, { signal } = {}) {
    return axios.post(`${this.url}/${id}/run`, params, { signal });
  }

  capabilities() {
    return axios.get(`${this.url}/capabilities`);
  }

  preview(params, { signal } = {}) {
    return axios.post(`${this.url}/preview`, params, { signal });
  }
}

export default new SavedReportPanelsAPI();
