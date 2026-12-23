/* global axios */
import ApiClient from './ApiClient';

class OpportunitiesAPI extends ApiClient {
  constructor() {
    super('opportunities', { accountScoped: true });
  }

  board(params = {}, options = {}) {
    return axios.get(`${this.url}/board`, { params, signal: options.signal });
  }

  getTasks(params = {}, options = {}) {
    return axios.get(this.url, { params, signal: options.signal });
  }

  getByContact(contactId, params = {}, options = {}) {
    return this.getTasks({ ...params, contact_id: contactId }, options);
  }

  show(id, options = {}) {
    return axios.get(`${this.url}/${id}`, { signal: options.signal });
  }

  move(id, payload) {
    return axios.post(`${this.url}/${id}/move`, payload);
  }

  win(id, payload = {}) {
    return axios.post(`${this.url}/${id}/win`, payload);
  }

  lose(id, payload) {
    return axios.post(`${this.url}/${id}/lose`, payload);
  }

  reopen(id, payload = {}) {
    return axios.post(`${this.url}/${id}/reopen`, payload);
  }
}

export default new OpportunitiesAPI();
