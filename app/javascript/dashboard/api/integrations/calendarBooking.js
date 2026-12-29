/* global axios */
import ApiClient from '../ApiClient';

export const CalendarResourcesAPI = new ApiClient(
  'integrations/calendar_resources',
  { accountScoped: true }
);
export const CalendarServicesAPI = new ApiClient(
  'integrations/calendar_services',
  { accountScoped: true }
);
export const CalendarSchedulesAPI = new ApiClient(
  'integrations/calendar_schedules',
  { accountScoped: true }
);

class CalendarBooking extends ApiClient {
  constructor() {
    super('integrations', { accountScoped: true });
  }

  setup() {
    return axios.get(`${this.url}/calendar_setup`);
  }

  start(businessType) {
    return axios.post(`${this.url}/calendar_setup`, {
      business_type: businessType,
    });
  }

  provisionResource(attributes) {
    return axios.post(`${this.url}/calendar_resources/provision`, attributes);
  }

  completeSetup() {
    return axios.post(`${this.url}/calendar_setup/complete`);
  }

  availability(params, { signal } = {}) {
    return axios.get(`${this.url}/calendar_availability`, { params, signal });
  }

  previewAI(params, { signal } = {}) {
    return axios.post(`${this.url}/calendar_ai_previews`, params, { signal });
  }

  externalNotices(resourceId, { signal } = {}) {
    return axios.get(
      `${this.url}/calendar_resources/${resourceId}/external_notices`,
      { signal }
    );
  }

  updateExternalNotices(resourceId, settings) {
    return axios.patch(
      `${this.url}/calendar_resources/${resourceId}/external_notices`,
      settings
    );
  }
}

export default new CalendarBooking();
