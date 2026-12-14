import SavedReportPanelsAPI from '../savedReportPanels';

describe('saved report panels preview', () => {
  afterEach(() => vi.unstubAllGlobals());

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
    await SavedReportPanelsAPI.run(
      42,
      { overrides: { range: { date_preset: 'today' } } },
      { signal }
    );
    expect(post).toHaveBeenCalledWith(
      `${SavedReportPanelsAPI.url}/42/run`,
      { overrides: { range: { date_preset: 'today' } } },
      { signal }
    );
  });
});
