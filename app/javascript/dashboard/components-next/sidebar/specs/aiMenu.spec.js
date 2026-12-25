import { buildCaptainMenu } from '../captainMenu';
import {
  arrangeAiMenu,
  AI_MENU_NAME,
  AI_CUSTOMERS_NAME,
  AI_TEAM_NAME,
  AI_TASKS_NAME,
} from '../aiMenu';
import { routes as captainRoutes } from 'dashboard/routes/dashboard/captain/captain.routes';
import copilotRoutes from 'dashboard/routes/dashboard/settings/copilot/copilot.routes';
import aiRoutes from 'dashboard/routes/dashboard/settings/ai/ai.routes';

const t = key => key;
const accountScopedRoute = (name, params) => ({ name, params });

const settingsChildren = (extra = []) => [
  { name: 'Settings Account Settings', label: 'Account', to: { name: 'a' } },
  {
    name: 'Settings AI',
    label: 'AI',
    icon: 'i-lucide-sparkles',
    to: { name: 'ai_settings_index' },
  },
  { name: 'Settings Agents', label: 'Agents', to: { name: 'agent_list' } },
  {
    name: 'Settings Copilot',
    label: 'Copilot',
    icon: 'i-woot-copilot',
    to: { name: 'copilot_settings_index' },
  },
  ...extra,
];

const buildItems = ({ isAdmin = true, captainExtra = [] } = {}) => [
  { name: 'Inbox', label: 'Inbox', to: { name: 'inbox_view' } },
  {
    name: 'Captain',
    icon: 'i-woot-captain',
    label: 'Captain',
    children: [
      ...buildCaptainMenu({ isAdmin, t, accountScopedRoute }),
      ...captainExtra,
    ],
  },
  { name: 'Contacts', label: 'Contacts', children: [] },
  { name: 'Reports', label: 'Reports', children: [] },
  { name: 'Settings', label: 'Settings', children: settingsChildren() },
];

const arrange = options => arrangeAiMenu(buildItems(options), { t });
const group = items => items.find(item => item.name === AI_MENU_NAME);

// Permissions of every target the menu points to, read from the real routes.
const metaByName = {};
const collect = list =>
  list.forEach(route => {
    if (route.name) metaByName[route.name] = route.meta;
    if (route.children) collect(route.children);
  });
collect(captainRoutes);
collect(copilotRoutes.routes);
collect(aiRoutes.routes);

const allowedFor = permissions => leaf => {
  const target = leaf.to.params?.navigationPath || leaf.to.name;
  const needed = metaByName[target]?.permissions || [];
  return !needed.length || needed.some(item => permissions.includes(item));
};
const visibleFor = (menu, permissions) =>
  group(menu)
    .children.map(child =>
      child.children
        ? { ...child, children: child.children.filter(allowedFor(permissions)) }
        : child
    )
    .filter(child =>
      child.children ? child.children.length : allowedFor(permissions)(child)
    );
const namesFor = (menu, permissions) =>
  visibleFor(menu, permissions).flatMap(child =>
    child.children ? child.children.map(item => item.name) : [child.name]
  );

describe('AI assistants menu', () => {
  it('sits between Reports and Settings and replaces the Captain entry', () => {
    const names = arrange().map(item => item.name);
    expect(names).toEqual([
      'Inbox',
      'Contacts',
      'Reports',
      AI_MENU_NAME,
      'Settings',
    ]);
  });

  it('has the three children and a collapsible, nested customers group', () => {
    const { children } = group(arrange());
    expect(children.map(child => child.name)).toEqual([
      AI_CUSTOMERS_NAME,
      AI_TEAM_NAME,
      AI_TASKS_NAME,
    ]);
    expect(children.map(child => child.label)).toEqual([
      'SIDEBAR_AI.FOR_CUSTOMERS',
      'SIDEBAR_AI.FOR_TEAM',
      'SIDEBAR_AI.SUPPORT_TASKS',
    ]);
    expect(children[0]).toMatchObject({ collapsible: true, nested: true });
  });

  it('keeps the internal routes of every original entry, once each', () => {
    const original = buildCaptainMenu({
      isAdmin: true,
      t,
      accountScopedRoute,
    });
    const customers = group(arrange()).children[0].children;
    const targets = customers.map(item => item.to.params.navigationPath);
    expect(new Set(targets).size).toBe(targets.length);
    original
      .filter(item => item.name !== 'Tools' && item.name !== 'MCP')
      .forEach(item => {
        expect(targets).toContain(item.to.params.navigationPath);
      });
  });

  it('shows Overview as Results and Tools plus MCP as one entry', () => {
    const customers = group(arrange()).children[0].children;
    expect(customers.find(item => item.name === 'Overview').label).toBe(
      'SIDEBAR_AI.RESULTS'
    );
    expect(customers.some(item => item.name === 'MCP')).toBe(false);
    const tools = customers.find(item => item.name === 'Tools');
    expect(tools.label).toBe('SIDEBAR.CAPTAIN_TOOLS');
    // The MCP page holds the tabs that reach both lists.
    expect(tools.to.params.navigationPath).toBe('captain_mcp_servers_index');
    expect(tools.activeOn).toEqual(
      expect.arrayContaining([
        'captain_tools_index',
        'captain_mcp_servers_index',
      ])
    );
  });

  it('keeps the create page marked on Results', () => {
    const overview = group(arrange()).children[0].children.find(
      item => item.name === 'Overview'
    );
    expect(overview.activeOn).toContain('captain_assistants_create_index');
  });

  it('shows an entry upstream might add to Captain inside For customers', () => {
    const invented = {
      name: 'Brand New',
      label: 'Brand new',
      to: { name: 'captain_assistants_index', params: { navigationPath: 'x' } },
    };
    const customers = group(arrange({ captainExtra: [invented] })).children[0]
      .children;
    expect(customers.at(-1)).toBe(invented);
  });

  it('removes AI and Copilot from Settings and keeps the rest', () => {
    const settings = arrange().find(item => item.name === 'Settings');
    expect(settings.children.map(child => child.name)).toEqual([
      'Settings Account Settings',
      'Settings Agents',
    ]);
  });

  it('keeps the original screens and routes of Copilot and support tasks', () => {
    const { children } = group(arrange());
    expect(children[1].to).toEqual({ name: 'copilot_settings_index' });
    expect(children[2].to).toEqual({ name: 'ai_settings_index' });
  });

  it('draws the initials in the language of the menu', () => {
    expect(group(arrange()).icon).toContain('ai-initials-ai');
    const es = arrangeAiMenu(buildItems(), {
      t: key => (key === 'SIDEBAR_AI.INITIALS' ? 'IA' : key),
    });
    expect(group(es).icon).toContain('ai-initials-ia');
  });

  it('leaves the menu alone when there is nothing to move', () => {
    const items = [{ name: 'Inbox', label: 'Inbox' }];
    expect(arrangeAiMenu(items, { t })).toBe(items);
  });

  it('works without a Settings group', () => {
    const items = buildItems().filter(item => item.name !== 'Settings');
    const names = arrangeAiMenu(items, { t }).map(item => item.name);
    expect(names.at(-1)).toBe(AI_MENU_NAME);
  });

  describe('Tools entry', () => {
    const toolsFor = open => {
      const canOpen = name => open.includes(name);
      const items = arrangeAiMenu(buildItems(), { t, canOpen });
      return group(items).children[0].children.find(
        item => item.name === 'Tools'
      );
    };

    it('opens MCP, which has the tabs, when both lists are open', () => {
      expect(
        toolsFor(['captain_tools_index', 'captain_mcp_servers_index']).to.params
          .navigationPath
      ).toBe('captain_mcp_servers_index');
    });

    it('opens custom tools when the account has no MCP', () => {
      expect(toolsFor(['captain_tools_index']).to.params.navigationPath).toBe(
        'captain_tools_index'
      );
    });

    it('opens MCP when the account has no custom tools', () => {
      expect(
        toolsFor(['captain_mcp_servers_index']).to.params.navigationPath
      ).toBe('captain_mcp_servers_index');
    });

    it('keeps the entry for the policy to hide when neither is open', () => {
      expect(toolsFor([]).to.params.navigationPath).toBe(
        'captain_mcp_servers_index'
      );
    });

    it('stays active on both pages in every case', () => {
      ['captain_tools_index', 'captain_mcp_servers_index'].forEach(only => {
        expect(toolsFor([only]).activeOn).toEqual(
          expect.arrayContaining([
            'captain_tools_index',
            'captain_mcp_servers_index',
          ])
        );
      });
    });
  });

  it('lets the initials take the same 15px slot as the other icons', () => {
    expect(group(arrange()).icon).toContain('!-me-[0.1875rem]');
  });

  describe('who sees what', () => {
    it('administrators see everything', () => {
      const names = namesFor(arrange({ isAdmin: true }), ['administrator']);
      expect(names).toEqual(
        expect.arrayContaining([
          'Overview',
          'Scenarios',
          'Settings',
          AI_TEAM_NAME,
          AI_TASKS_NAME,
        ])
      );
    });

    it('agents see only the customer entries they already had', () => {
      const names = namesFor(arrange({ isAdmin: false }), ['agent']);
      expect(names).toEqual(
        expect.arrayContaining(['Overview', 'FAQs', 'Documents', 'Tools'])
      );
      expect(names).not.toContain(AI_TEAM_NAME);
      expect(names).not.toContain(AI_TASKS_NAME);
      expect(names).not.toContain('Settings');
    });

    it('a custom role without those permissions sees no menu at all', () => {
      expect(
        namesFor(arrange({ isAdmin: false }), ['conversation_manage'])
      ).toEqual([]);
    });
  });
});
