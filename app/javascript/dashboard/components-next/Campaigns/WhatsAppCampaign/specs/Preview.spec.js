import { shallowMount, mount } from '@vue/test-utils';
import { ref } from 'vue';
import VueDOMPurifyHTML from 'vue-dompurify-html';
import MessagePreviewCard from '../MessagePreviewCard.vue';
import AccountInformationCard from '../AccountInformationCard.vue';
import TemplatePreview from 'dashboard/components-next/template-preview/TemplatePreview.vue';

vi.mock('dashboard/composables/store', () => ({ useMapGetter: () => ref([]) }));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, te: () => false }),
}));

describe('campaign previews', () => {
  it('renders safely while account health is absent', async () => {
    const wrapper = shallowMount(AccountInformationCard);
    expect(wrapper.text()).toContain(
      'CAMPAIGN.WHATSAPP.FORM.ACCOUNT_INFORMATION'
    );
    await wrapper.setProps({
      healthData: { messaging_limit_tier: 'TIER_1K', quality_rating: 'GREEN' },
    });
    await wrapper.setProps({ healthData: null });
    expect(wrapper.exists()).toBe(true);
  });

  it('uses campaign media instead of template examples, including clearing media', async () => {
    const wrapper = shallowMount(TemplatePreview, {
      props: {
        platform: 'whatsapp',
        mediaUrl: 'https://example.com/campaign.jpg',
        template: {
          name: 'image',
          components: [
            {
              type: 'HEADER',
              format: 'IMAGE',
              example: { header_handle: ['https://example.com/sample.jpg'] },
            },
            { type: 'BODY', text: 'Hello' },
          ],
        },
      },
    });
    expect(wrapper.vm.processedTemplate.image_url).toBe(
      'https://example.com/campaign.jpg'
    );
    await wrapper.setProps({ mediaUrl: '' });
    expect(wrapper.vm.processedTemplate.image_url).toBe('');
    await wrapper.setProps({ mediaUrl: null });
    expect(wrapper.vm.processedTemplate.image_url).toBe(
      'https://example.com/sample.jpg'
    );
  });
  it('renders image, body, footer and buttons inside the same chat bubble', () => {
    const wrapper = mount(MessagePreviewCard, {
      global: { plugins: [VueDOMPurifyHTML] },
      props: {
        processedParams: {
          body: { 1: 'Sofia' },
          header: { media_url: 'https://example.com/campaign.jpg' },
        },
        template: {
          name: 'offer',
          category: 'MARKETING',
          components: [
            { type: 'HEADER', format: 'IMAGE' },
            { type: 'BODY', text: 'Hello {{1}}' },
            { type: 'FOOTER', text: 'Monday to Friday' },
            {
              type: 'BUTTONS',
              buttons: [{ type: 'QUICK_REPLY', text: 'Tell me more' }],
            },
          ],
        },
      },
    });
    const bubble = wrapper.get('[data-campaign-preview-bubble]');
    expect(bubble.get('img').attributes('src')).toBe(
      'https://example.com/campaign.jpg'
    );
    expect(bubble.text()).toContain('Hello Sofia');
    expect(bubble.text()).toContain('Monday to Friday');
    expect(bubble.text()).toContain('Tell me more');
    wrapper.unmount();
  });

  it('distinguishes an absent inbox, loading and failed account health and offers retry', async () => {
    const wrapper = shallowMount(AccountInformationCard);
    expect(wrapper.text()).toContain('ACCOUNT_INFORMATION.EMPTY_STATE');
    await wrapper.setProps({ hasInbox: true, isLoading: true });
    expect(wrapper.text()).toContain('ACCOUNT_INFORMATION.LOADING');
    expect(wrapper.text()).not.toContain('ACCOUNT_INFORMATION.EMPTY_STATE');
    await wrapper.setProps({ isLoading: false, hasError: true });
    expect(wrapper.text()).toContain('ACCOUNT_INFORMATION.ERROR');
    wrapper.findComponent({ name: 'Button' }).vm.$emit('click');
    expect(wrapper.emitted('retry')).toHaveLength(1);
    await wrapper.setProps({
      hasError: false,
      healthData: { messaging_limit_tier: 'TIER_1K' },
    });
    expect(wrapper.text()).not.toContain('ACCOUNT_INFORMATION.ERROR');
    wrapper.unmount();
  });
});
