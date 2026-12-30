import { ref } from 'vue';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import { shallowMount, mount } from '@vue/test-utils';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useCampaignAnalytics } from 'dashboard/composables/useCampaignAnalytics';
import CampaignMessage from '../CampaignMessage.vue';

vi.mock('dashboard/composables/useAdmin');
vi.mock('dashboard/composables/store', () => ({ useMapGetter: () => ref([]) }));
vi.mock('dashboard/composables/useCampaignAnalytics');
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ accountScopedRoute: name => ({ name }) }),
}));
vi.mock('shared/composables/useExactTimestamp', () => ({
  useExactTimestamp: () => () => 'timestamp',
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

describe('campaign title navigation', () => {
  it.each([
    [true, true, true],
    [true, false, false],
    [false, true, false],
  ])('admin=%s analytics=%s link=%s', (admin, analytics, linked) => {
    useAdmin.mockReturnValue({ isAdmin: ref(admin) });
    useCampaignAnalytics.mockReturnValue({ canViewAnalytics: ref(analytics) });
    const wrapper = shallowMount(CampaignMessage, {
      props: {
        recipient: {
          id: 1,
          campaign: { id: 1, title: 'Member offer' },
          sent_at: 100,
          status: 'sent',
          message_content: 'Hello',
        },
      },
      global: { stubs: { RouterLink: { template: '<a><slot /></a>' } } },
    });
    expect(wrapper.find('a').exists()).toBe(linked);
    expect(wrapper.text()).toContain('Member offer');
  });
  it('renders a complete image template outside a persisted Message component', () => {
    useAdmin.mockReturnValue({ isAdmin: ref(false) });
    useCampaignAnalytics.mockReturnValue({ canViewAnalytics: ref(false) });
    const wrapper = mount(CampaignMessage, {
      global: { plugins: [VueDOMPurifyHTML] },
      props: {
        recipient: {
          id: 5,
          campaign: { id: 6, title: 'Season offer' },
          sent_at: 100,
          status: 'read',
          message_content: 'Hello member',
          template: {
            name: 'season',
            category: 'MARKETING',
            header: { format: 'IMAGE' },
            buttons: [{ type: 'QUICK_REPLY', text: 'Tell me more' }],
          },
          attachments: [
            { file_type: 'image', data_url: 'https://example.com/image.jpg' },
          ],
        },
      },
    });
    expect(wrapper.get('img').attributes('src')).toBe(
      'https://example.com/image.jpg'
    );
    expect(wrapper.text()).toContain('Hello member');
    expect(wrapper.text()).toContain('Tell me more');
    wrapper.unmount();
  });
});
