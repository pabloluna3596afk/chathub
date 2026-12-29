import { computed, ref, unref, watch } from 'vue';
import { useElementBounding, useWindowSize } from '@vueuse/core';

const FALLBACK_SIZE = 200;
const SAFE_MARGIN = 16;
const GAP = 8;

/**
 * Auto-position a floating element based on available viewport space.
 *
 * @param {Ref} triggerRef - Trigger element ref
 * @param {Ref} dropdownRef - Dropdown/popover element ref
 * @param {Ref} enabled - Whether to calculate position
 * @param {Object} options
 * @param {Ref}    [options.container] - Constraining container ref
 * @param {Ref}    [options.horizontalBounds] - Visible left/right edges when an overlay covers the container
 * @param {number} [options.margin=16] - Min distance from viewport/container edges
 * @param {string} [options.align='end'] - 'start', 'end', or 'center' for a lateral popover
 * @param {number} [options.inlineOffset=0] - Space reserved before a lateral popover
 * @param {string} [options.side='bottom'] - Preferred side when it has enough space
 */
export function useDropdownPosition(
  triggerRef,
  dropdownRef,
  enabled,
  {
    container = null,
    horizontalBounds = null,
    margin = SAFE_MARGIN,
    gap = GAP,
    inlineOffset = 0,
    align = 'end',
    side = 'bottom',
    measureNaturalHeight = false,
    lockPlacement = false,
  } = {}
) {
  const trigger = useElementBounding(triggerRef);
  const dropdown = useElementBounding(dropdownRef);
  const bounds = useElementBounding(container);
  const naturalHeight = ref(0);
  const { width: winWidth, height: winHeight } = useWindowSize();

  const isRTL = computed(
    () =>
      unref(enabled) &&
      document.querySelector('#app[dir]')?.getAttribute('dir') === 'rtl'
  );

  // Whether to anchor to the left edge of the trigger
  const anchorLeft = computed(() => (align !== 'end') !== isRTL.value);

  const verticalClass = computed(() => {
    if (!unref(enabled)) return 'top-full mt-2';
    const dh = measureNaturalHeight
      ? naturalHeight.value || dropdown.height.value || FALLBACK_SIZE
      : dropdown.height.value || FALLBACK_SIZE;
    const spaceBelow = winHeight.value - trigger.bottom.value;
    const spaceAbove = trigger.top.value;
    if (side === 'top' && spaceAbove >= dh + gap + margin)
      return 'bottom-full mb-2';
    // Only flip above if it fits there; otherwise stay below (more room or equal)
    if (spaceBelow >= dh + margin) return 'top-full mt-2';
    if (spaceAbove >= dh + margin) return 'bottom-full mb-2';
    return spaceBelow >= spaceAbove ? 'top-full mt-2' : 'bottom-full mb-2';
  });

  // Relative mode: Tailwind class + style for absolute-in-parent dropdowns
  const position = computed(() => {
    if (!unref(enabled)) return { class: 'top-full mt-2', style: {} };

    const dw = dropdown.width.value || FALLBACK_SIZE;
    const leftBound = unref(container) ? bounds.left.value : 0;
    const rightBound = unref(container) ? bounds.right.value : winWidth.value;
    const style = {};

    if (anchorLeft.value) {
      const available = rightBound - trigger.left.value;
      const overflow = dw - available;
      style.left = overflow > 0 ? `-${overflow}px` : '0px';
    } else {
      const available = trigger.right.value - leftBound;
      const overflow = dw - available;
      style.right = overflow > 0 ? `-${overflow}px` : '0px';
    }

    return { class: verticalClass.value, style };
  });

  const shouldPlaceAbove = () => {
    const dh = measureNaturalHeight
      ? naturalHeight.value || dropdown.height.value || FALLBACK_SIZE
      : dropdown.height.value || FALLBACK_SIZE;
    const spaceBelow = winHeight.value - trigger.bottom.value;
    const spaceAbove = trigger.top.value;
    return (
      ((side === 'top' || (side === 'inline-end' && align === 'center')) &&
        spaceAbove >= dh + gap + margin) ||
      (spaceBelow < dh + margin &&
        (spaceAbove >= dh + margin || spaceAbove > spaceBelow))
    );
  };
  const lockedAbove = ref(null);

  // Fixed mode: styles for teleported popovers
  const fixedPosition = computed(() => {
    if (!unref(enabled)) return { class: 'fixed z-[9999]', style: {} };
    const dw = dropdown.width.value || FALLBACK_SIZE;
    const spaceBelow = winHeight.value - trigger.bottom.value;
    const spaceAbove = trigger.top.value;
    const style = {};
    const placeAbove = lockedAbove.value ?? shouldPlaceAbove();
    const visibleBounds = unref(horizontalBounds);
    const leftBound = Math.max(
      0,
      visibleBounds?.left ?? (unref(container) ? bounds.left.value : 0)
    );
    const rightBound = Math.min(
      winWidth.value,
      visibleBounds?.right ??
        (unref(container) ? bounds.right.value : winWidth.value)
    );
    if (side === 'inline-end' && winWidth.value >= 768) {
      const inlineGap = gap + inlineOffset;
      const available = isRTL.value
        ? trigger.left.value - leftBound
        : rightBound - trigger.right.value;
      if (available >= dw + inlineGap + margin) {
        const top =
          align === 'center'
            ? trigger.top.value +
              (trigger.height.value - dropdown.height.value) / 2
            : trigger.top.value;
        style.top = `${Math.max(margin, top)}px`;
        style.maxHeight = `${Math.max(0, winHeight.value - Math.max(margin, top) - margin)}px`;
        if (isRTL.value)
          style.right = `${winWidth.value - trigger.left.value + inlineGap}px`;
        else style.left = `${trigger.right.value + inlineGap}px`;
        return { class: 'fixed z-[9999]', style };
      }
    }

    if (placeAbove) {
      style.bottom = `${winHeight.value - trigger.top.value + gap}px`;
      style.maxHeight = `${Math.max(0, spaceAbove - gap - margin)}px`;
    } else {
      style.top = `${trigger.bottom.value + gap}px`;
      style.maxHeight = `${Math.max(0, spaceBelow - gap - margin)}px`;
    }

    // Horizontal
    if (anchorLeft.value) {
      const left = trigger.left.value;
      if (left + dw > rightBound - margin) {
        style.right = `${winWidth.value - rightBound + margin}px`;
      } else {
        style.left = `${Math.max(leftBound + margin, left)}px`;
      }
    } else {
      const right = winWidth.value - trigger.right.value;
      if (trigger.right.value - dw < leftBound + margin) {
        style.left = `${leftBound + margin}px`;
      } else {
        style.right = `${Math.max(winWidth.value - rightBound + margin, right)}px`;
      }
    }

    return { class: 'fixed z-[9999]', style };
  });

  const updatePosition = () => {
    trigger.update();
    dropdown.update();
    if (measureNaturalHeight) {
      naturalHeight.value =
        dropdownRef.value?.querySelector('[data-popover-scroll-content]')
          ?.scrollHeight || 0;
    }
    if (unref(container)) bounds.update();
    if (lockPlacement && unref(enabled)) lockedAbove.value = shouldPlaceAbove();
  };

  // Update position when dropdown opens to ensure RTL state is current
  watch(
    () => unref(enabled),
    isEnabled => {
      if (isEnabled) updatePosition();
      else lockedAbove.value = null;
    }
  );

  return { position, fixedPosition, updatePosition };
}
