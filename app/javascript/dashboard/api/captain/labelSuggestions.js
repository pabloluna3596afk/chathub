/* global axios */
import ApiClient from '../ApiClient';

class LabelSuggestionsAPI extends ApiClient {
  constructor() {
    super('captain/label_suggestions', { accountScoped: true });
  }

  // What ChatHub has learned about this account's labels (administrators only). Every state comes from the server.
  getPanel() {
    return axios.get(this.url);
  }

  // The team's ×: the proposal goes away for everyone in this chat and does not come back.
  dismiss(conversationId) {
    return axios.delete(
      `${this.baseUrl()}/conversations/${conversationId}/label_suggestion`
    );
  }
}

export default new LabelSuggestionsAPI();
