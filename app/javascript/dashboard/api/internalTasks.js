/* global axios */
import ApiClient from './ApiClient';

class InternalTasksAPI extends ApiClient {
  constructor() {
    super('internal_tasks', { accountScoped: true });
  }

  getByConversation(conversationId) {
    return axios.get(
      `${this.baseUrl()}/conversations/${conversationId}/internal_tasks`
    );
  }

  createForConversation(conversationId, payload) {
    return axios.post(
      `${this.baseUrl()}/conversations/${conversationId}/internal_tasks`,
      { internal_task: payload }
    );
  }

  getTimeline(conversationId) {
    return axios.get(
      `${this.baseUrl()}/conversations/${conversationId}/timeline`
    );
  }

  getTasks(params = {}, { signal } = {}) {
    return axios.get(this.url, { params, signal });
  }

  getSummary(params = {}, { signal } = {}) {
    return axios.get(`${this.url}/summary`, { params, signal });
  }

  getContext(params, { signal } = {}) {
    return axios.get(`${this.url}/context`, { params, signal });
  }

  createForContact(contactId, payload) {
    return axios.post(this.url, {
      contact_id: contactId,
      internal_task: payload,
    });
  }

  undo(id, completionEventId) {
    return axios.post(`${this.url}/${id}/undo`, {
      completion_event_id: completionEventId,
    });
  }

  bulk(ids, operation, payload = {}) {
    return axios.post(`${this.url}/bulk`, {
      ids,
      operation,
      internal_task: payload,
    });
  }

  get(id, { signal } = {}) {
    return axios.get(`${this.url}/${id}`, { signal });
  }

  claim(id) {
    return axios.post(`${this.url}/${id}/claim`);
  }

  start(id) {
    return axios.post(`${this.url}/${id}/start`);
  }

  complete(id, payload = {}) {
    return axios.post(`${this.url}/${id}/complete`, payload);
  }

  update(id, payload) {
    return axios.patch(`${this.url}/${id}`, { internal_task: payload });
  }

  addComment(id, comment) {
    return axios.post(`${this.url}/${id}/comment`, { comment });
  }
}

export default new InternalTasksAPI();
