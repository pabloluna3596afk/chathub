import { onBeforeUnmount } from 'vue';
import { createTooltip, destroyTooltip } from 'floating-vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const SHOW_DELAY = 300;

// One tooltip for the whole table: a directive per cell would mount hundreds of
// poppers. It only speaks when it adds something: text that is cut, or the extra
// detail a cell declares in `data-tip`.
export const useTableTooltip = () => {
  let target = null;
  let shown = false;
  let timer;

  const hide = () => {
    clearTimeout(timer);
    if (shown) destroyTooltip(target);
    shown = false;
    target = null;
  };

  const contentFor = element => {
    if (element.dataset.tip) return element.dataset.tip;
    return element.scrollWidth > element.clientWidth
      ? element.textContent.trim().replace(/\s+/g, ' ')
      : '';
  };

  const show = event => {
    if (!window.matchMedia('(hover: hover)').matches) return;
    const element = event.target.closest?.('[data-tip], .truncate');
    if (element === target) return;
    hide();
    if (!element) return;
    target = element;
    timer = setTimeout(() => {
      const content = element.isConnected && contentFor(element);
      if (!content) return;
      shown = true;
      createTooltip(
        element,
        {
          content,
          triggers: [],
          placement: 'bottom-start',
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        },
        {}
      ).show();
    }, SHOW_DELAY);
  };

  onBeforeUnmount(hide);

  return {
    mouseover: show,
    mouseleave: hide,
    focusout: hide,
    mousedown: hide,
    keydown: hide,
    wheel: hide,
  };
};
