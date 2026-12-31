import calendarBooking from '../integrations/calendarBooking';

describe('external notices', () => {
  const originalAxios = window.axios;
  const axiosMock = { get: vi.fn(), post: vi.fn(), patch: vi.fn() };

  beforeEach(() => {
    window.axios = axiosMock;
    vi.clearAllMocks();
  });

  afterEach(() => {
    window.axios = originalAxios;
  });

  it('fetches the cost explanation and drafts for one resource', () => {
    calendarBooking.externalNotices(4);
    expect(axiosMock.get).toHaveBeenCalledWith(
      '/api/v1/integrations/calendar_resources/4/external_notices',
      { signal: undefined }
    );
    expect(axiosMock.post).not.toHaveBeenCalled();
  });

  it('keeps free and paid opt-ins distinct without submitting templates', () => {
    const settings = {
      external_notices_enabled: true,
      external_paid_templates: false,
    };
    calendarBooking.updateExternalNotices(4, settings);
    expect(axiosMock.patch).toHaveBeenCalledWith(
      '/api/v1/integrations/calendar_resources/4/external_notices',
      settings
    );
    expect(axiosMock.post).not.toHaveBeenCalled();
  });
});
