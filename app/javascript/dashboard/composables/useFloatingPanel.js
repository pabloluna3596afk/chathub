import { computed, inject, onBeforeUnmount, ref, toValue, watch } from 'vue';

export const FLOATING_PANEL_CLASS = '!m-0 inset-auto';
export const FLOATING_PANEL_MAX_HEIGHT = 320;

export function useFloatingPanel(trigger, panel, open, force = false) {
  const dialogTarget = inject('dialogPortalTarget', null);
  const target = ref('body');
  const floating = ref(false);
  const element = computed(() => toValue(panel)?.$el || toValue(panel));
  let shownPanel;

  const resolveContext = () => {
    const anchor = toValue(trigger)?.$el || toValue(trigger);
    const owner = anchor?.closest(
      'dialog, [data-floating-panel][popover=manual]'
    );
    target.value = owner || toValue(dialogTarget) || 'body';
    let clipped = false;
    for (let node = anchor?.parentElement; node; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (
        /(auto|scroll|hidden|clip)/.test(
          `${style.overflowX} ${style.overflowY} ${style.overflow}`
        )
      ) {
        clipped = true;
        break;
      }
    }
    floating.value = Boolean(
      toValue(force) || owner || toValue(dialogTarget) || clipped
    );
  };

  watch(
    [open, () => toValue(trigger), () => toValue(force)],
    ([value]) => {
      if (value) resolveContext();
    },
    { flush: 'sync', immediate: true }
  );
  const hide = () => {
    if (shownPanel?.isConnected) shownPanel.hidePopover();
    shownPanel = undefined;
  };
  watch(
    [open, element, floating, target],
    ([isOpen, node, isFloating]) => {
      hide();
      if (isOpen && isFloating && node?.showPopover) {
        node.setAttribute('popover', 'manual');
        node.showPopover();
        shownPanel = node;
      }
    },
    { flush: 'post' }
  );
  onBeforeUnmount(hide);

  return { isFloating: floating, teleportTarget: target };
}
