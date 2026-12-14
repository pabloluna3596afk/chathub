import SavedReportPanelsAPI from '../savedReportPanels';

describe('saved report panels preview', () => {
  afterEach(() => vi.unstubAllGlobals());

  it('uses the same structured temporary context for export and does not update the panel', async () => {
    const post = vi.fn().mockResolvedValue({ data: new Blob() });
    vi.stubGlobal('axios', { post });
    const overrides = {
      filters: [
        {
          operation: 'remove',
          attribute_key: 'inbox_id',
          custom_attribute_type: '',
        },
      ],
    };
    await SavedReportPanelsAPI.export(42, { overrides });
    expect(post).toHaveBeenCalledWith(
      `${SavedReportPanelsAPI.url}/42/export`,
      { overrides },
      { responseType: 'blob' }
    );
  });

  it('requests a conversion proposal independently of persistence', async () => {
    const post = vi.fn().mockResolvedValue({ data: { errors: [] } });
    vi.stubGlobal('axios', { post });
    await SavedReportPanelsAPI.conversionPreview(42);
    expect(post).toHaveBeenCalledWith(
      `${SavedReportPanelsAPI.url}/42/conversion_preview`
    );
  });

  it('posts the draft configuration to the collection preview with request cancellation', async () => {
    const post = vi.fn().mockResolvedValue({ data: { panel_id: null } });
    vi.stubGlobal('axios', { post });
    const params = { saved_report_panel: { name: '', widgets: [] } };
    const signal = new AbortController().signal;

    const response = await SavedReportPanelsAPI.preview(params, { signal });

    expect(post).toHaveBeenCalledWith(
      `${SavedReportPanelsAPI.url}/preview`,
      params,
      { signal }
    );
    expect(response.data.panel_id).toBeNull();
  });

  it('allows a new date range to cancel the previous saved-panel run', async () => {
    const post = vi.fn().mockResolvedValue({ data: { widgets: [] } });
    vi.stubGlobal('axios', { post });
    const signal = new AbortController().signal;
    await SavedReportPanelsAPI.run(42, { since: 1, until: 2 }, { signal });
    expect(post).toHaveBeenCalledWith(
      `${SavedReportPanelsAPI.url}/42/run`,
      { since: 1, until: 2 },
      { signal }
    );
  });
});
