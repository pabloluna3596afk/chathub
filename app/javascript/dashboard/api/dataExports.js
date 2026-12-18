/* global axios */
import ApiClient from './ApiClient';

class DataExportsAPI extends ApiClient {
  constructor() {
    super('data_exports', { accountScoped: true });
  }

  get(params = {}, config = {}) {
    return axios.get(this.url, { ...config, params });
  }

  show(id, config = {}) {
    return axios.get(`${this.url}/${id}`, config);
  }

  schema(config = {}) {
    return axios.get(`${this.url}/schema`, config);
  }

  preview(options, config = {}) {
    return axios.post(`${this.url}/preview`, options, config);
  }

  retry(id) {
    return axios.post(`${this.url}/${id}/retry`);
  }

  rerun(id) {
    return axios.post(`${this.url}/${id}/rerun`);
  }

  download(id) {
    return axios.get(`${this.url}/${id}/download`);
  }
}

export default new DataExportsAPI();
