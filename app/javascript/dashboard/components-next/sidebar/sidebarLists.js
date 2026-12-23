export const SIDEBAR_VISIBLE_ITEM_LIMIT = 5;

export const getVisibleSidebarItems = (items, activeName, showAll) => {
  if (showAll) return items;
  const firstItems = items.slice(0, SIDEBAR_VISIBLE_ITEM_LIMIT);
  const activeItem = items.find(child => child.name === activeName);
  if (activeItem && !firstItems.includes(activeItem)) {
    return [...firstItems.slice(0, SIDEBAR_VISIBLE_ITEM_LIMIT - 1), activeItem];
  }
  return firstItems;
};
