import { shallowMount } from '@vue/test-utils';
import { computed } from 'vue';
import { createI18n } from 'vue-i18n';
import { HeatmapChart } from '@chatwoot/viz';
import BaseHeatmap from '../heatmaps/BaseHeatmap.vue';
import ReportContainer from '../../ReportContainer.vue';
import BarChart from 'shared/components/charts/BarChart.vue';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountTimezone: computed(() => 'UTC') }),
}));

vi.mock('dashboard/composables/useReportMetrics', () => ({
  useReportMetrics: () => ({
    calculateTrend: () => 0,
    isAverageMetricType: () => false,
  }),
}));

it('localizes day, week, month and year axes with the current language', async () => {
  const i18n = createI18n({
    legacy: false,
    locale: 'en',
    messages: {},
    missingWarn: false,
  });
  const wrapper = shallowMount(ReportContainer, {
    props: {
      groupBy: { period: 'day' },
      reportKeys: { CONVERSATIONS: 'conversations_count' },
    },
    global: {
      plugins: [i18n],
      mocks: {
        $store: {
          getters: {
            getCurrentRole: 'administrator',
            getAccountReports: {
              isFetching: {},
              data: {
                conversations_count: [
                  {
                    timestamp: new Date(2026, 11, 16, 12).getTime() / 1000,
                    value: 2,
                  },
                ],
              },
            },
          },
        },
      },
    },
  });
  expect(wrapper.getComponent(BarChart).props('data').categories).toEqual([
    'Dec 16',
  ]);
  i18n.global.locale.value = 'es';
  await wrapper.vm.$nextTick();
  expect(wrapper.getComponent(BarChart).props('data').categories).toEqual([
    '16 dic',
  ]);
  await wrapper.setProps({ groupBy: { period: 'week' } });
  expect(wrapper.getComponent(BarChart).props('data').categories).toEqual([
    '13 dic - 19 dic',
  ]);
  await wrapper.setProps({ groupBy: { period: 'month' } });
  expect(wrapper.getComponent(BarChart).props('data').categories).toEqual([
    'dic 2026',
  ]);
  await wrapper.setProps({ groupBy: { period: 'year' } });
  expect(wrapper.getComponent(BarChart).props('data').categories).toEqual([
    '2026',
  ]);
  wrapper.unmount();
});

it('updates weekdays and dates when account language arrives after mount', async () => {
  const i18n = createI18n({ legacy: false, locale: 'en', messages: {} });
  const wrapper = shallowMount(BaseHeatmap, {
    props: {
      heatmapData: [
        { timestamp: new Date(2026, 11, 16, 12).getTime() / 1000, value: 2 },
      ],
      ariaLabel: 'Traffic',
      formatValue: String,
    },
    global: { plugins: [i18n] },
  });
  expect(
    wrapper.getComponent(HeatmapChart).props('data').rows[0]
  ).toMatchObject({
    label: 'Wednesday',
    description: 'Dec 16, 2026',
  });
  i18n.global.locale.value = 'es';
  await wrapper.vm.$nextTick();
  expect(
    wrapper.getComponent(HeatmapChart).props('data').rows[0]
  ).toMatchObject({
    label: 'miércoles',
    description: '16 dic 2026',
  });
  i18n.global.locale.value = 'pt_BR';
  await wrapper.vm.$nextTick();
  expect(wrapper.getComponent(HeatmapChart).props('data').rows[0].label).toBe(
    'quarta-feira'
  );
  wrapper.unmount();
});
