import { ref } from 'vue';
import { shallowMount, flushPromises } from '@vue/test-utils';
import { useAlert } from 'dashboard/composables';
import ConversationReports from '../Index.vue';
import ReportFilters from '../components/ReportFilters.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

const { dispatch, canExport, isCloudFeatureEnabled } = vi.hoisted(() => ({
  dispatch: vi.fn(),
  canExport: { current: null },
  isCloudFeatureEnabled: vi.fn(),
}));
vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
  useTrack: vi.fn(),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: ref({ id: 1 }),
    isCloudFeatureEnabled,
  }),
}));
vi.mock('../components/ReportFilters.vue', () => ({
  default: {
    name: 'ReportFilters',
    emits: ['filterChange'],
    template: '<div />',
  },
}));
vi.mock('../ReportContainer.vue', () => ({
  default: { name: 'ReportContainer', template: '<div />' },
}));
vi.mock('../components/ReportHeader.vue', () => ({
  default: { name: 'ReportHeader', template: '<header><slot /></header>' },
}));

describe('Conversation report downloads', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    dispatch.mockResolvedValue();
    canExport.current = ref(false);
    isCloudFeatureEnabled.mockImplementation(() => canExport.current.value);
  });

  const mountPage = () =>
    shallowMount(ConversationReports, {
      global: {
        stubs: { ReportHeader: { template: '<header><slot /></header>' } },
        mocks: { $t: key => key },
      },
    });

  it('explains a disabled export capability without offering a download', () => {
    const wrapper = mountPage();
    expect(isCloudFeatureEnabled).toHaveBeenCalledWith(
      FEATURE_FLAGS.REPORT_EXPORT
    );
    expect(wrapper.findComponent(Button).exists()).toBe(false);
    expect(wrapper.text()).toContain('REPORT.DOWNLOAD_UNAVAILABLE');
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('uses the selected period and business hours for an allowed download', async () => {
    canExport.current.value = true;
    const wrapper = mountPage();
    wrapper.findComponent(ReportFilters).vm.$emit('filterChange', {
      from: 1797897600,
      to: 1797983999,
      groupBy: { period: 'day' },
      businessHours: true,
    });
    await wrapper.findComponent(Button).vm.$emit('click');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith(
      'downloadConversationsSummaryReports',
      expect.objectContaining({
        from: 1797897600,
        to: 1797983999,
        businessHours: true,
      })
    );
    expect(useAlert).not.toHaveBeenCalled();
  });

  it('shows the server reason when permission changes before the request completes', async () => {
    canExport.current.value = true;
    dispatch.mockRejectedValueOnce({
      response: { status: 403, data: { error: 'Report exports are disabled' } },
    });
    const wrapper = mountPage();
    await wrapper.findComponent(Button).vm.$emit('click');
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith('Report exports are disabled');
  });

  it('shows a translated error when no server reason is available', async () => {
    canExport.current.value = true;
    dispatch.mockRejectedValueOnce(new Error('Network unavailable'));
    const wrapper = mountPage();
    await wrapper.findComponent(Button).vm.$emit('click');
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith('REPORT.DOWNLOAD_FAILED');
  });

  it('removes the action if the account loses the capability while open', async () => {
    canExport.current.value = true;
    const wrapper = mountPage();
    expect(wrapper.findComponent(Button).exists()).toBe(true);
    canExport.current.value = false;
    await flushPromises();
    expect(wrapper.findComponent(Button).exists()).toBe(false);
    expect(wrapper.text()).toContain('REPORT.DOWNLOAD_UNAVAILABLE');
  });
});
