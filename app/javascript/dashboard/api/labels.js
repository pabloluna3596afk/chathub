/* global axios */
import CacheEnabledApiClient from './CacheEnabledApiClient';

class LabelsAPI extends CacheEnabledApiClient {
  constructor() {
    super('labels', { accountScoped: true });
  }

  // eslint-disable-next-line class-methods-use-this
  get cacheModelName() {
    return 'label';
  }

  // Read only where it is shown: the cached list stays light for the whole app.
  getConversationCounts() {
    return axios.get(`${this.url}/conversation_counts`);
  }

  getDeletionPreview(ids) {
    return axios.post(`${this.url}/deletion_preview`, { ids });
  }
}

export default new LabelsAPI();
