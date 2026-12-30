/* global axios */
import ApiClient from './ApiClient';

class PipelineStagesAPI extends ApiClient {
  constructor() {
    super('pipeline_stages', { accountScoped: true });
  }

  reorder(ids) {
    return axios.post(`${this.url}/reorder`, { ids });
  }

  remove(id, params = {}) {
    return axios.delete(`${this.url}/${id}`, { params });
  }

  create(payload) {
    return super.create(payload);
  }

  update(id, payload) {
    return super.update(id, payload);
  }

  list(options = {}) {
    return axios.get(this.url, { signal: options.signal });
  }
}

export default new PipelineStagesAPI();
