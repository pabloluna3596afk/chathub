import {
  computed,
  inject,
  onBeforeUnmount,
  ref,
  shallowRef,
  toValue,
  watch,
} from 'vue';

export const FLOATING_PANEL_CLASS = '!m-0 inset-auto';
export const FLOATING_PANEL_MAX_HEIGHT = 320;
export const FLOATING_PANEL_Z_INDEX = 10050;
export const FLOATING_TOOLTIP_Z_INDEX = FLOATING_PANEL_Z_INDEX + 1;

export function useFloatingPanel(trigger, panel, open, force = false) {
  const dialogTarget = inject('dialogPortalTarget', null);
  const owner = shallowRef(null);
  const clipped = ref(false);
  const provided = computed(() => toValue(dialogTarget) || null);
  // Stay in the closest top-layer owner, unless it holds a portal the consumer positions itself.
  const target = computed(() =>
    owner.value && !owner.value.contains(provided.value)
      ? owner.value
      : provided.value || 'body'
  );
  const usesTopLayer = computed(
    () => target.value === 'body' || target.value.matches('dialog, [popover]')
  );
  const floating = computed(() =>
    Boolean(toValue(force) || owner.value || provided.value || clipped.value)
  );
  const element = computed(() => toValue(panel)?.$el || toValue(panel));
  let shownPanel;

  const resolveContext = () => {
    const anchor = toValue(trigger)?.$el || toValue(trigger);
    owner.value =
      anchor?.closest('dialog, [data-floating-panel][popover=manual]') || null;
    clipped.value = false;
    for (let node = anchor?.parentElement; node; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (
        /(auto|scroll|hidden|clip)/.test(
          `${style.overflowX} ${style.overflowY} ${style.overflow}`
        )
      ) {
        clipped.value = true;
        break;
      }
    }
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
      if (isOpen && isFloating && usesTopLayer.value && node?.showPopover) {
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
