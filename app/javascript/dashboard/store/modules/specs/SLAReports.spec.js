import { createStore } from 'vuex';
import slaReports from '../SLAReports';
import api from 'dashboard/api/slaReports';

vi.mock('dashboard/api/slaReports', () => ({
  default: { get: vi.fn(), getMetrics: vi.fn() },
}));

describe('SLA report failures', () => {
  it.each([
    ['get', 'reportsError'],
    ['getMetrics', 'metricsError'],
  ])(
    'marks a rejected %s as an error instead of presenting zero data',
    async (action, flag) => {
      const store = createStore({
        modules: {
          slaReports: {
            ...slaReports,
            state: structuredClone(slaReports.state),
          },
        },
      });
      api[action].mockRejectedValue({ response: { status: 401 } });
      await store.dispatch(`slaReports/${action}`, {});
      expect(store.getters['slaReports/getUIFlags'][flag]).toBe('access');
      expect(store.getters['slaReports/getUIFlags'].isFetching).toBe(false);
      expect(store.getters['slaReports/getUIFlags'].isFetchingMetrics).toBe(
        false
      );
    }
  );

  it('recovers from a failure on retry and retains the independent metric error', async () => {
    const store = createStore({
      modules: {
        slaReports: { ...slaReports, state: structuredClone(slaReports.state) },
      },
    });
    api.get.mockRejectedValueOnce({ response: { status: 500 } });
    await store.dispatch('slaReports/get', {});
    expect(store.getters['slaReports/getUIFlags'].reportsError).toBe('load');
    api.getMetrics.mockRejectedValueOnce({ response: { status: 403 } });
    await store.dispatch('slaReports/getMetrics', {});
    api.get.mockResolvedValueOnce({
      data: { payload: [], meta: { count: 0, current_page: 1 } },
    });
    await store.dispatch('slaReports/get', {});
    expect(store.getters['slaReports/getUIFlags'].reportsError).toBe(null);
    expect(store.getters['slaReports/getUIFlags'].metricsError).toBe('access');
  });
});
