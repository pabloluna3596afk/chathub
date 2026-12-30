import { shallowMount } from '@vue/test-utils';
import CampaignList from '../Pages/CampaignPage/CampaignList.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';

vi.mock('dashboard/composables/useCampaignTime', () => ({
  useCampaignTime: () => ({ formatCampaignTime: value => `date-${value}` }),
}));
vi.mock('shared/composables/useMessageFormatter', () => ({
  useMessageFormatter: () => ({ formatMessage: value => value }),
}));

const campaign = {
  id: 1,
  title: 'Appointments',
  enabled: false,
  campaign_status: 'active',
  scheduled_at: 100,
  inbox: { id: 2, name: 'Support' },
};

it.each(['draft', 'active', 'processing', 'completed'])(
  'keeps the SMS edit eligibility for %s and deletion last',
  campaign_status => {
    const row = { ...campaign, campaign_status };
    const wrapper = shallowMount(CampaignList, { props: { campaigns: [row] } });
    const actions = wrapper
      .getComponent(ListTable)
      .vm.$attrs['row-actions'](row);
    expect(actions.map(item => item.action)).toEqual(
      ['draft', 'active'].includes(campaign_status)
        ? ['edit', 'delete']
        : ['delete']
    );
    wrapper.unmount();
  }
);

it('filters live chat by enabled, preserving false, and uses the common row actions', () => {
  const wrapper = shallowMount(CampaignList, {
    props: { campaigns: [campaign], isLiveChatType: true },
  });
  const table = wrapper.getComponent(ListTable);
  const status = table.props('columns').find(column => column.key === 'status');
  expect(status.filter.value(campaign)).toBe(false);
  expect(status.filter.options.map(option => option.value)).toEqual([
    true,
    false,
  ]);
  table.vm.$emit('action', { row: campaign, action: 'edit' });
  expect(wrapper.emitted('edit')).toEqual([[campaign]]);
  table.vm.$emit('action', { row: campaign, action: 'delete' });
  expect(wrapper.emitted('delete')).toEqual([[campaign]]);
  wrapper.unmount();
});

it('uses raw dates for order, hides a sole inbox and exposes multiple inboxes as a category', async () => {
  const wrapper = shallowMount(CampaignList, {
    props: { campaigns: [campaign] },
  });
  const columns = () => wrapper.getComponent(ListTable).props('columns');
  expect(columns().some(column => column.key === 'inbox')).toBe(false);
  expect(
    columns()
      .find(column => column.key === 'scheduled_at')
      .sortValue(campaign)
  ).toBe(100);
  await wrapper.setProps({
    campaigns: [
      campaign,
      { ...campaign, id: 3, inbox: { id: 4, name: 'Sales' } },
    ],
  });
  expect(
    columns().find(column => column.key === 'inbox').filter.options
  ).toHaveLength(2);
  wrapper.unmount();
});
