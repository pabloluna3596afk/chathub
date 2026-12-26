// Regroups the Captain and Copilot entries under one "Assistants" group.
// It takes the menu exactly as Sidebar.vue builds it, so routes, permissions
// and labels of the original entries stay untouched. To go back to the
// upstream layout, remove the single arrangeAiMenu() call in Sidebar.vue.
export const AI_MENU_NAME = 'AI';
export const AI_CUSTOMERS_NAME = 'AI Customers';
export const AI_TEAM_NAME = 'AI Team';
export const AI_TASKS_NAME = 'AI Tasks';

const CAPTAIN_ITEM = 'Captain';
const SETTINGS_ITEM = 'Settings';
const AI_SETTINGS_ITEM = 'Settings AI';
const COPILOT_SETTINGS_ITEM = 'Settings Copilot';
const REPORTS_ITEM = 'Reports';

const TOOLS = 'Tools';
const MCP = 'MCP';
// Upstream shows one "Tools" entry. The MCP page carries the tabs for both
// lists, so the single entry opens it and is active on either page. If only
// one of the two pages is open to this account, the entry opens that one.
const mergeTools = (children, canOpen) => {
  const tools = children.find(child => child.name === TOOLS);
  const mcp = children.find(child => child.name === MCP);
  if (!tools || !mcp) return children;
  return children.flatMap(child => {
    if (child === mcp) return [];
    if (child !== tools) return child;
    const target =
      !canOpen(mcp.to.params?.navigationPath) &&
      canOpen(tools.to.params?.navigationPath)
        ? tools
        : mcp;
    return {
      ...target,
      name: TOOLS,
      label: tools.label,
      activeOn: [...tools.activeOn, ...mcp.activeOn],
    };
  });
};

const withResultsLabel = (children, t) =>
  children.map(child =>
    child.name === 'Overview'
      ? {
          ...child,
          label: t('SIDEBAR_AI.RESULTS'),
          activeOn: [...child.activeOn, 'captain_assistants_create_index'],
        }
      : child
  );

export const arrangeAiMenu = (items, { t, canOpen = () => true }) => {
  const captain = items.find(item => item.name === CAPTAIN_ITEM);
  const settings = items.find(item => item.name === SETTINGS_ITEM);
  const settingsChildren = settings?.children || [];
  const copilot = settingsChildren.find(
    child => child.name === COPILOT_SETTINGS_ITEM
  );
  const tasks = settingsChildren.find(child => child.name === AI_SETTINGS_ITEM);
  if (!captain && !copilot && !tasks) return items;

  const children = [
    captain && {
      name: AI_CUSTOMERS_NAME,
      label: t('SIDEBAR_AI.FOR_CUSTOMERS'),
      icon: captain.icon,
      collapsible: true,
      nested: true,
      children: withResultsLabel(
        mergeTools(captain.children || [], canOpen),
        t
      ),
    },
    copilot && {
      ...copilot,
      name: AI_TEAM_NAME,
      label: t('SIDEBAR_AI.FOR_TEAM'),
    },
    tasks && {
      ...tasks,
      name: AI_TASKS_NAME,
      label: t('SIDEBAR_AI.SUPPORT_TASKS'),
      icon: 'i-lucide-repeat',
    },
  ].filter(Boolean);

  const group = {
    name: AI_MENU_NAME,
    label: t('SIDEBAR_AI.GROUP'),
    icon:
      t('SIDEBAR_AI.INITIALS') === 'IA'
        ? 'i-woot-ai-initials-ia !w-[1.125rem] !h-4 !-me-[0.1875rem]'
        : 'i-woot-ai-initials-ai !w-[1.125rem] !h-4 !-me-[0.1875rem]',
    children,
  };

  const rest = items
    .filter(item => item !== captain)
    .map(item =>
      item === settings
        ? {
            ...item,
            children: settingsChildren.filter(
              child => child !== copilot && child !== tasks
            ),
          }
        : item
    );
  const settingsAt = rest.findIndex(item => item.name === SETTINGS_ITEM);
  const reportsAt = rest.findIndex(item => item.name === REPORTS_ITEM);
  const at = settingsAt >= 0 ? settingsAt : reportsAt + 1;
  return [...rest.slice(0, at), group, ...rest.slice(at)];
};
