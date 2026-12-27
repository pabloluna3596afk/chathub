import { shallowMount } from '@vue/test-utils';
import CampaignsAPI from 'dashboard/api/campaigns';
import WhatsAppCampaignForm from '../Pages/CampaignPage/WhatsAppCampaign/WhatsAppCampaignForm.vue';

vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  const values = {
    'campaigns/getUIFlags': {},
    'labels/getLabels': [{ id: 3, title: 'Season' }],
    'inboxes/getWhatsAppInboxes': [{ id: 1, name: 'Sales' }],
    'inboxes/getFilteredWhatsAppTemplates': () => [],
  };
  return { useMapGetter: key => ref(values[key]) };
});
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({ defaultValues: {} }),
}));
vi.mock('dashboard/api/campaigns');

describe('WhatsAppCampaignForm', () => {
  it('keeps the draft editable while the parent saves or reports an API error', async () => {
    vi.mocked(CampaignsAPI.previewAudience).mockResolvedValue({ data: {} });
    const wrapper = shallowMount(WhatsAppCampaignForm, {
      props: {
        selectedCampaign: {
          id: 4,
          title: 'Repeat customers',
          inbox_id: 1,
          color: '#1f93ff',
          audience: [{ type: 'Label', id: 3 }],
          campaign_status: 'draft',
        },
      },
      global: {
        stubs: { DialogFormFooter: { template: '<footer><slot /></footer>' } },
      },
    });
    const title = wrapper.findComponent({ name: 'Input' });
    title.vm.$emit('update:modelValue', 'Repeat customers revised');
    await wrapper.vm.$nextTick();
    const saveDraft = wrapper
      .findAllComponents({ name: 'Button' })
      .find(
        button =>
          button.props('label') ===
          'CAMPAIGN.WHATSAPP.CREATE.FORM.BUTTONS.SAVE_DRAFT'
      );

    saveDraft.vm.$emit('click');
    await wrapper.vm.$nextTick();

    expect(wrapper.emitted('submit')[0][0]).toMatchObject({
      title: 'Repeat customers revised',
      inbox_id: 1,
      campaign_status: 'draft',
      audience: [{ type: 'Label', id: 3 }],
    });
    expect(title.props('modelValue')).toBe('Repeat customers revised');
    expect(saveDraft.attributes('disabled')).toBeUndefined();
  });
});
