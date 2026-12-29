export const WHATSAPP_CAMPAIGN_COLUMNS = [
  {
    key: 'title',
    sortKey: 'title',
    label: 'CAMPAIGN.WHATSAPP.LIST.COLUMNS.TITLE',
    class: 'w-[30%]',
  },
  {
    key: 'status',
    sortKey: 'campaign_status',
    label: 'CAMPAIGN.WHATSAPP.LIST.COLUMNS.STATUS',
    class: 'w-[14%]',
  },
  {
    key: 'inbox',
    sortKey: 'inbox',
    label: 'CAMPAIGN.WHATSAPP.LIST.COLUMNS.INBOX',
    class: 'w-[18%]',
  },
  {
    key: 'scheduled_at',
    sortKey: 'scheduled_at',
    label: 'CAMPAIGN.WHATSAPP.LIST.COLUMNS.DATE',
  },
  {
    key: 'audience',
    sortKey: 'audience',
    label: 'CAMPAIGN.WHATSAPP.LIST.COLUMNS.AUDIENCE',
    numeric: true,
    class: 'w-[9%]',
  },
  {
    key: 'delivered',
    sortKey: 'delivered',
    label: 'CAMPAIGN.WHATSAPP.LIST.COLUMNS.DELIVERED',
    numeric: true,
    class: 'w-[9%]',
  },
];
