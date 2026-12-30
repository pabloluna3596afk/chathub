import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import CampaignDeliveryTable from '../Pages/CampaignAnalyticsPage/CampaignDeliveryTable.vue';

vi.mock('@vueuse/core', async importOriginal => ({
  ...(await importOriginal()),
  useBreakpoints: () => ({ smaller: () => ref(true) }),
}));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => ({ params: { accountId: 1 } }),
}));

it('keeps the provider failure reason visible in the shared mobile delivery card', () => {
  const wrapper = mount(CampaignDeliveryTable, {
    props: {
      deliveries: [
        {
          contact: { id: 5, name: 'Ana Rivera', phone_number: '+593990000001' },
          status: 'failed',
          error_message: 'Message undeliverable',
          error_code: '131026',
        },
      ],
    },
    global: { stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  });
  const card = wrapper.get('[data-compact-card]');
  expect(card.text()).toContain('Ana Rivera');
  expect(card.text()).toContain('+593990000001');
  expect(card.text()).toContain('Message undeliverable');
  expect(card.get('a').attributes('target')).toBe('_blank');
});
