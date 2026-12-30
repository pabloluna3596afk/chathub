import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import SMSCampaignForm from '../Pages/CampaignPage/SMSCampaign/SMSCampaignForm.vue';

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: {
      value: { calendar_timezone: 'America/Guayaquil', locale: 'es' },
    },
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key => ref(key.endsWith('getUIFlags') ? {} : []),
}));
vi.mock('dashboard/api/campaigns', () => ({
  default: { previewAudience: vi.fn().mockResolvedValue({ data: {} }) },
}));
const campaign = {
  id: 1,
  title: 'SMS',
  message: 'Hello',
  inbox_id: 2,
  scheduled_at: Date.parse('2026-12-30T15:00:00Z') / 1000,
  audience: [{ id: 1, type: 'Label' }],
};
let wrapper;
beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(new Date('2026-12-27T15:00:00Z'));
  wrapper = shallowMount(SMSCampaignForm, {
    props: { selectedCampaign: campaign },
  });
});
afterEach(() => {
  wrapper.unmount();
  vi.useRealTimers();
});
it('hydrates and saves SMS in the account zone', async () => {
  expect(wrapper.vm.state.scheduledAt).toBe('2026-12-30T10:00');
  wrapper.vm.state.scheduledAt = '2026-12-31T11:00';
  await wrapper.vm.handleSubmit();
  expect(wrapper.emitted('submit')[0][0].scheduled_at).toBe(
    '2026-12-31T16:00:00.000Z'
  );
});
it('blocks a schedule that expires after the page was opened', async () => {
  vi.setSystemTime(new Date('2026-12-30T15:01:00Z'));
  await wrapper.vm.handleSubmit();
  expect(wrapper.emitted('submit')).toBeUndefined();
});
it('allows an unscheduled draft', async () => {
  wrapper.vm.state.scheduledAt = '';
  await wrapper.vm.handleSaveDraft();
  expect(wrapper.emitted('submit')[0][0]).toEqual(
    expect.objectContaining({ campaign_status: 'draft', scheduled_at: null })
  );
});
it('rejects a missing date in the scheduling screen', async () => {
  wrapper.vm.state.scheduledAt = '';
  await wrapper.vm.handleSubmit();
  expect(wrapper.emitted('submit')).toBeUndefined();
});
