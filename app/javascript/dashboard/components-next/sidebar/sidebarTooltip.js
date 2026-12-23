import { createTooltip, destroyTooltip } from 'floating-vue';
import { useResizeObserver } from '@vueuse/core';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const states = new WeakMap();
let activeTarget;

export const vSidebarTooltip = {
  mounted(el, binding) {
    states.get(el)?.dispose();
    const state = { value: binding.value, active: false };
    const hide = () => {
      state.active = false;
      destroyTooltip(el);
      if (activeTarget === el) activeTarget = undefined;
    };
    state.hide = hide;
    const show = () => {
      if (activeTarget && activeTarget !== el) states.get(activeTarget)?.hide();
      destroyTooltip(el);
      state.active = true;
      activeTarget = el;
      const value = state.value;
      const label = el.querySelector('[data-sidebar-label], .truncate') || el;
      if (!value.always && label.scrollWidth <= label.clientWidth) return;
      const content =
        value.content || label.textContent.trim().replace(/\s+/g, ' ');
      const tooltip = createTooltip(
        el,
        {
          content,
          triggers: [],
          placement: 'right',
          flip: false,
          shift: true,
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
          onApplyShow: () => {
            const popper = document.getElementById(
              el.getAttribute('aria-describedby')
            );
            if (
              popper &&
              popper.getBoundingClientRect().width + 12 >
                window.innerWidth - el.getBoundingClientRect().right
            ) {
              tooltip.options.value.placement = 'bottom';
            }
          },
        },
        {}
      );
      tooltip.show();
    };
    const resize = () => {
      if (state.active) show();
    };
    el.addEventListener('mouseenter', show);
    el.addEventListener('focusin', show);
    el.addEventListener('mouseleave', hide);
    el.addEventListener('focusout', hide);
    window.addEventListener('resize', resize);
    const { stop: stopObserving } = useResizeObserver(el, resize);
    state.dispose = () => {
      hide();
      el.removeEventListener('mouseenter', show);
      el.removeEventListener('focusin', show);
      el.removeEventListener('mouseleave', hide);
      el.removeEventListener('focusout', hide);
      window.removeEventListener('resize', resize);
      stopObserving();
    };
    states.set(el, state);
  },
  updated(el, binding) {
    const state = states.get(el);
    if (state) state.value = binding.value;
  },
  beforeUnmount(el) {
    const state = states.get(el);
    states.delete(el);
    state?.dispose();
  },
};
