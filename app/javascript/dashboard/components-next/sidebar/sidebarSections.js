// Fixed headings for the long groups. Items are matched by name, so the menu
// keeps its upstream order and anything not listed stays above the headings.
export const SIDEBAR_SECTIONS = Object.freeze({
  Reports: [
    {
      key: 'PERFORMANCE',
      items: [
        'Reports Agent',
        'Reports Team',
        'Reports Inbox',
        'Reports Label',
      ],
    },
    { key: 'QUALITY', items: ['Reports CSAT', 'Reports SLA', 'Reports Bot'] },
  ],
  Settings: [
    {
      key: 'PEOPLE',
      items: [
        'Settings Agents',
        'Settings Teams',
        'Settings Agent Assignment',
        'Settings Custom Roles',
      ],
    },
    {
      key: 'CHANNELS',
      items: [
        'Settings Inboxes',
        'Settings Templates',
        'Settings Flows',
        'Settings Citas',
      ],
    },
    {
      key: 'SERVICE',
      items: [
        'Settings Canned Responses',
        'Settings Macros',
        'Settings Labels',
        'Settings Custom Attributes',
        'Settings Sales Pipeline',
        'Conversation Workflow',
        'Settings Sla',
      ],
    },
    {
      key: 'AI_AUTOMATION',
      items: [
        'Settings AI',
        'Settings Copilot',
        'Settings Agent Bots',
        'Settings Automation',
        'Settings Business Rules',
      ],
    },
    {
      key: 'SYSTEM',
      items: [
        'Settings Integrations',
        'Settings Data',
        'Settings Security',
        'Settings Audit Logs',
      ],
    },
  ],
});

export const groupSidebarChildren = (name, children, t) => {
  const sections = SIDEBAR_SECTIONS[name];
  if (!sections || !children) return children;

  const listed = new Set(sections.flatMap(section => section.items));
  return [
    ...children.filter(child => !listed.has(child.name)),
    ...sections
      .map(({ key, items }) => ({
        name: `${name} ${key}`,
        label: t(`SIDEBAR_PRESENTATION.SECTIONS.${key}`),
        isSection: true,
        children: items.flatMap(item =>
          children.filter(child => child.name === item)
        ),
      }))
      .filter(section => section.children.length),
  ];
};
