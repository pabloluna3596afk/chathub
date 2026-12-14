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

  conversionPreview(id) {
    return axios.post(`${this.url}/${id}/conversion_preview`);
  }

  preview(params, { signal } = {}) {
    return axios.post(`${this.url}/preview`, params, { signal });
  }

  export(id, params = {}) {
    if (params.overrides) {
      return axios.post(`${this.url}/${id}/export`, params, {
        responseType: 'blob',
      });
    }
    return axios.get(`${this.url}/${id}/export`, {
      params,
      responseType: 'blob',
    });
  }
}

export default new SavedReportPanelsAPI();
