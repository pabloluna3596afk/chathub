import { dashboardTooltip } from 'dashboard/helper/nativeTitleTooltip';

const sidebarBinding = (element, binding) => {
  const label =
    element.querySelector('[data-sidebar-label], .truncate') || element;
  return {
    ...binding,
    value: {
      ...binding.value,
      content:
        binding.value.content || label.textContent.trim().replace(/\s+/g, ' '),
      placement: 'right',
      // Collapsed groups open a panel that already carries their name.
      disabled: binding.value.always === false,
    },
  };
};

export const vSidebarTooltip = {
  beforeMount(element, binding) {
    dashboardTooltip.beforeMount(element, sidebarBinding(element, binding));
  },
  mounted(element, binding) {
    dashboardTooltip.updated(element, sidebarBinding(element, binding));
  },
  updated(element, binding) {
    dashboardTooltip.updated(element, sidebarBinding(element, binding));
  },
  beforeUnmount: dashboardTooltip.beforeUnmount,
};
