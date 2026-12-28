vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: {
      value: { calendar_timezone: 'America/Guayaquil', locale: 'en' },
    },
  }),
}));
import { mount, flushPromises } from '@vue/test-utils';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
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
    await wrapper.get('tbody [aria-haspopup]').trigger('click');
    await flushPromises();
    const actions = wrapper.getComponent(DropdownMenu).findAll('button');
    expect(actions.map(button => button.text())).toEqual([
      'CAMPAIGN.WHATSAPP.LIST.VIEW_ANALYTICS',
      'CAMPAIGN.WHATSAPP.LIST.DELETE',
    ]);
    await actions[0].trigger('click');
    await wrapper.get('tbody [aria-haspopup]').trigger('click');
    await flushPromises();
    await wrapper
      .getComponent(DropdownMenu)
      .findAll('button')[1]
      .trigger('click');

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
