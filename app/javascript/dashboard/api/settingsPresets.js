/* global axios */
import ApiClient from './ApiClient';

class SettingsPresetsAPI extends ApiClient {
  constructor() {
    super('settings_presets', { accountScoped: true });
  }

  get(area) {
    return axios.get(this.url, { params: { area } });
  }
}

export default new SettingsPresetsAPI();
