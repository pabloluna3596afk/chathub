vi.mock('@vueuse/core', async importOriginal => {
  const { ref } = await import('vue');
  return {
    ...(await importOriginal()),
    useElementSize: () => ({ width: ref(1200) }),
  };
});
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: {
      value: { calendar_timezone: 'America/Guayaquil', locale: 'en' },
    },
  }),
}));
import { mount } from '@vue/test-utils';
vi.mock('vue-router', () => ({
  useRoute: () => ({ path: '/accounts/1/campaigns/whatsapp' }),
}));
import WhatsAppCampaignsTable from '../Pages/CampaignPage/WhatsAppCampaign/WhatsAppCampaignsTable.vue';

describe('WhatsAppCampaignsTable', () => {
  const campaign = {
    id: 1,
    title: 'Summer campaign',
    campaign_status: 'completed',
    inbox: { id: 1, name: 'Sales', channel_type: 'Channel::Whatsapp' },
    execution_stats: { audience_total: 5, delivered: 2, read: 1 },
  };

  beforeEach(() => {
    window.chatwootConfig = { isEnterprise: 'true' };
  });

  it.each(['draft', 'active'])(
    'opens %s for editing through a named button',
    async status => {
      const item = { ...campaign, campaign_status: status };
      const wrapper = mount(WhatsAppCampaignsTable, {
        props: { campaigns: [item] },
      });

      await wrapper.get('td button').trigger('click');

      expect(wrapper.emitted('edit')).toEqual([[item]]);
      expect(wrapper.emitted('showDetail')).toBeUndefined();
    }
  );

  it.each(['processing', 'completed'])(
    'opens %s details through a named button',
    async status => {
      const item = { ...campaign, campaign_status: status };
      const wrapper = mount(WhatsAppCampaignsTable, {
        props: { campaigns: [item] },
      });

      expect(wrapper.get('td button').text()).toBe(item.title);
      await wrapper.get('td button').trigger('click');

      expect(wrapper.emitted('showDetail')).toEqual([[item]]);
      expect(wrapper.emitted('edit')).toBeUndefined();
    }
  );

  it('names icon actions and does not open details when an action is selected', async () => {
    const wrapper = mount(WhatsAppCampaignsTable, {
      props: { campaigns: [campaign] },
    });
    const actions = wrapper.findAll('tbody button[aria-label]');
    expect(actions.map(button => button.attributes('aria-label'))).toEqual([
      'CAMPAIGN.WHATSAPP.LIST.VIEW_ANALYTICS',
      'CAMPAIGN.WHATSAPP.LIST.DELETE',
    ]);
    await actions[0].trigger('click');
    await actions[1].trigger('click');

    expect(wrapper.emitted('analytics')).toEqual([[campaign]]);
    expect(wrapper.emitted('delete')).toEqual([[campaign]]);
    expect(wrapper.emitted('showDetail')).toBeUndefined();
  });

  it('shows the filtered empty state', () => {
    const wrapper = mount(WhatsAppCampaignsTable, {
      props: { campaigns: [], emptyMessage: 'No matching campaigns' },
    });

    expect(wrapper.text()).toContain('No matching campaigns');
    expect(wrapper.findAll('button')).toHaveLength(0);
  });
});
