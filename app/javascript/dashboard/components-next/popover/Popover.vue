<script setup>
import {
  ref,
  computed,
  watch,
  nextTick,
  provide,
  useId,
  onBeforeUnmount,
} from 'vue';
import { vOnClickOutside } from '@vueuse/components';
import {
  useBreakpoints,
  breakpointsTailwind,
  useEventListener,
  useTimeoutFn,
} from '@vueuse/core';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { showModal } from 'dashboard/helper/overlayFocus';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  anchor: { type: Object, default: null },
  manual: { type: Boolean, default: false },
  gap: { type: Number, default: 8 },
  inlineOffset: { type: Number, default: 0 },
  container: { type: Object, default: null },
  horizontalBounds: { type: Object, default: null },
  contentRole: { type: String, default: undefined },
  surfaceClass: {
    type: String,
    default: 'bg-n-alpha-3 backdrop-blur-[100px] shadow-xl rounded-xl',
  },
  scrollContent: { type: Boolean, default: true },
  ariaLabel: { type: String, default: '' },
  openOnHover: { type: Boolean, default: false },
  lockPlacement: { type: Boolean, default: false },
  labelledby: { type: String, default: '' },
  describedby: { type: String, default: '' },
  mobileSheet: { type: Boolean, default: false },
  focusContent: { type: Boolean, default: false },
  align: {
    type: String,
    default: 'end',
    validator: v => ['start', 'end', 'center'].includes(v),
  },
  side: {
    type: String,
    default: 'bottom',
    validator: value => ['top', 'bottom', 'inline-end'].includes(value),
  },
  disableMobileView: {
    type: Boolean,
    default: false,
  },
  closeOnScroll: {
    type: Boolean,
    default: true,
  },
  repositionOnScroll: {
    type: Boolean,
    default: false,
  },
  showContentBorder: {
    type: Boolean,
    default: true,
  },
});

const emit = defineEmits(['show', 'hide']);

const triggerId = useId();
const modalRef = ref(null);
provide('dialogPortalTarget', modalRef);
const isActive = ref(false);
const isPinned = ref(false);
const hasPointerRested = ref(false);
const triggerRef = ref(null);
const anchorRef = computed(() => props.anchor || triggerRef.value);
const popoverRef = ref(null);
const mobileContentRef = ref(null);

const breakpoints = useBreakpoints(breakpointsTailwind);
const belowMd = breakpoints.smaller('md');
const isMobile = computed(() => !props.disableMobileView && belowMd.value);
const showPopover = computed(() => isActive.value && !isMobile.value);

const { fixedPosition, updatePosition } = useDropdownPosition(
  anchorRef,
  popoverRef,
  showPopover,
  {
    align: props.align,
    side: props.side,
    lockPlacement: props.lockPlacement,
    measureNaturalHeight: props.repositionOnScroll,
    gap: props.gap,
    inlineOffset: props.inlineOffset,
    container: computed(() => props.container),
    horizontalBounds: computed(() => props.horizontalBounds),
  }
);

const SCROLL_CLOSE_THRESHOLD = 24;
const triggerTopAtOpen = ref(0);
const REST_DELAY = 160;
const REST_TOLERANCE = 6;
const { start: startRestTimer, stop: stopRestTimer } = useTimeoutFn(
  () => {
    hasPointerRested.value = true;
  },
  REST_DELAY,
  { immediate: false }
);

const show = async ({ pinned = true } = {}) => {
  isPinned.value = pinned;
  isActive.value = true;
  triggerTopAtOpen.value = anchorRef.value?.getBoundingClientRect().top ?? 0;
  if (!isMobile.value) {
    await nextTick();
    updatePosition();
  }
  if (props.focusContent) {
    await nextTick();
    (popoverRef.value || mobileContentRef.value)
      ?.querySelector('button')
      ?.focus();
  }
  emit('show');
};

const hide = (restoreFocus = false) => {
  if (!isActive.value) return;
  modalRef.value?.close();
  isActive.value = false;
  isPinned.value = false;
  hasPointerRested.value = false;
  stopRestTimer();
  if (props.focusContent) triggerRef.value?.querySelector('button')?.focus();
  emit('hide', restoreFocus === true);
};

// The teleported popover tracks its trigger while ancestors scroll; allow
// small drift (trackpad inertia), but close once the trigger moves further.
useEventListener(
  window,
  'scroll',
  event => {
    if (!showPopover.value) return;
    if (popoverRef.value?.contains(event.target)) return;
    const bounds = anchorRef.value?.getBoundingClientRect();
    if (!bounds) {
      hide();
      return;
    }
    if (props.repositionOnScroll) {
      if (
        bounds.bottom <= 0 ||
        bounds.top >= window.innerHeight ||
        bounds.right <= 0 ||
        bounds.left >= window.innerWidth
      ) {
        hide();
        return;
      }
      updatePosition();
      return;
    }
    if (!props.closeOnScroll) return;
    const top = bounds.top;
    if (Math.abs(top - triggerTopAtOpen.value) > SCROLL_CLOSE_THRESHOLD) {
      hide();
    }
  },
  { capture: true, passive: true }
);

useEventListener(window, 'resize', () => {
  if (!props.repositionOnScroll || !showPopover.value) return;
  const bounds = anchorRef.value?.getBoundingClientRect();
  if (
    !bounds ||
    bounds.bottom <= 0 ||
    bounds.top >= window.innerHeight ||
    bounds.right <= 0 ||
    bounds.left >= window.innerWidth
  ) {
    hide();
    return;
  }
  updatePosition();
});

const HOVER_CLOSE_DELAY = 150;
const toggle = async () => {
  if (isActive.value) hide();
  else await show();
};

const { start: scheduleHoverHide, stop: cancelHoverHide } = useTimeoutFn(
  hide,
  HOVER_CLOSE_DELAY,
  { immediate: false }
);

// Touch and pen keep the click behaviour, so a tap does not open and close at once.
// The mobile modal covers the trigger, so leaving the trigger would close it; it opens on click.
const isMouseHover = event =>
  props.openOnHover && !isMobile.value && event.pointerType === 'mouse';

const onPointerEnter = async event => {
  if (!isMouseHover(event)) return;
  cancelHoverHide();
  if (!isActive.value) await show({ pinned: false });
};

const onPointerLeave = event => {
  if (!isMouseHover(event) || isPinned.value) return;
  scheduleHoverHide();
};

const restAnchor = { x: 0, y: 0 };

const restartRestTimer = event => {
  restAnchor.x = event.clientX;
  restAnchor.y = event.clientY;
  startRestTimer();
};

const onContentPointerEnter = async event => {
  await onPointerEnter(event);
  if (isMouseHover(event)) restartRestTimer(event);
};

const onContentPointerMove = event => {
  if (!isMouseHover(event) || hasPointerRested.value) return;
  const distance = Math.hypot(
    event.clientX - restAnchor.x,
    event.clientY - restAnchor.y
  );
  if (distance > REST_TOLERANCE) restartRestTimer(event);
};

const onContentPointerLeave = event => {
  stopRestTimer();
  onPointerLeave(event);
};

const pin = () => {
  cancelHoverHide();
  isPinned.value = true;
};

// A click on a popover that hover opened pins it, so it does not close under the cursor.
const onTriggerClick = async () => {
  if (props.manual) return;
  if (isActive.value && !isPinned.value) pin();
  else await toggle();
};

// Native modality supplies focus containment, background isolation and restoration.
watch([isActive, isMobile], async ([active, mobile]) => {
  await nextTick();
  if (active && mobile && !modalRef.value?.open) showModal(modalRef.value);
});

// Recalculate position when switching from mobile to desktop while open
watch(isMobile, async mobile => {
  if (!isActive.value || mobile) return;
  await nextTick();
  updatePosition();
});

const handleClickOutside = event => {
  if (anchorRef.value?.contains(event.target)) return;
  hide();
};

// Selectors for teleported elements that should not trigger close
const clickOutsideIgnore = [
  'dialog[open]',
  'dialog.ProseMirror-prompt-backdrop',
  '[data-combobox-dropdown]',
  '[data-menu-popover]',
  '[data-popover-content]',
];

// An overlay opened from inside the popover teleports out of it, so its own Escape handler
// registers after this one and cannot stop it. Leave Escape to whichever overlay the key
// was pressed in; closing the popover out from under it would discard the work in progress.
const isNestedOverlay = event => {
  const overlay = event.target?.closest?.(clickOutsideIgnore.join(','));
  return Boolean(
    overlay &&
      overlay !== popoverRef.value &&
      overlay !== mobileContentRef.value
  );
};

useKeyboardEvents({
  Escape: {
    action: event => {
      if (isActive.value && !isMobile.value && !isNestedOverlay(event)) {
        event.preventDefault();
        hide(true);
      }
    },
    allowOnFocusedInput: true,
  },
});

defineExpose({ show, hide, toggle, pin, updatePosition });
onBeforeUnmount(() => {
  cancelHoverHide();
  stopRestTimer();
  modalRef.value?.close();
});
</script>

<template>
  <span
    :id="triggerId"
    ref="triggerRef"
    class="inline-flex"
    @click="onTriggerClick"
    @pointerenter="onPointerEnter"
    @pointerleave="onPointerLeave"
  >
    <slot :is-open="isActive" :is-pinned="isPinned" />
  </span>

  <TeleportWithDirection to="body">
    <!-- Mobile: centered modal with backdrop -->
    <dialog
      v-if="isActive && isMobile"
      ref="modalRef"
      :aria-label="ariaLabel || undefined"
      :aria-labelledby="ariaLabel ? undefined : labelledby || triggerId"
      :aria-describedby="describedby || undefined"
      tabindex="-1"
      data-popover-backdrop
      class="fixed inset-0 m-0 border-0 p-0 w-full max-w-none h-dvh max-h-none z-[9999] flex justify-center bg-transparent [&::backdrop]:bg-n-alpha-black1"
      :class="
        mobileSheet
          ? 'items-end'
          : 'items-start pt-[clamp(3rem,15dvh,12rem)] pb-[max(1rem,env(safe-area-inset-bottom))]'
      "
      @cancel.prevent="$event.target === modalRef && hide()"
      @close="$event.target === modalRef && hide()"
    >
      <div
        ref="mobileContentRef"
        v-on-click-outside="[
          handleClickOutside,
          { ignore: clickOutsideIgnore },
        ]"
        data-popover-content
        class="relative flex flex-col w-full bg-n-alpha-3 backdrop-blur-[100px] shadow-xl"
        :class="
          mobileSheet
            ? 'max-h-[82dvh] rounded-t-xl pb-[env(safe-area-inset-bottom)]'
            : 'max-w-lg max-h-full mx-4 rounded-xl'
        "
      >
        <div
          class="flex-1 min-h-0 overflow-y-auto overscroll-contain rounded-xl"
        >
          <slot
            name="content"
            :hide="hide"
            :is-mobile="isMobile"
            :pin="pin"
            :is-pinned="isPinned"
            :has-pointer-rested="hasPointerRested"
          />
        </div>
      </div>
    </dialog>

    <!-- Desktop: fixed popover -->
    <div
      v-else-if="showPopover"
      ref="popoverRef"
      v-on-click-outside="[handleClickOutside, { ignore: clickOutsideIgnore }]"
      :role="contentRole"
      :aria-label="ariaLabel || undefined"
      :aria-labelledby="labelledby || undefined"
      data-popover-content
      :class="[fixedPosition.class, surfaceClass]"
      :style="fixedPosition.style"
      class="flex flex-col"
      @pointerenter="onContentPointerEnter"
      @pointermove="onContentPointerMove"
      @pointerleave="onContentPointerLeave"
    >
      <div
        class="flex-1 min-h-0 overscroll-contain rounded-xl max-h-[inherit]"
        data-popover-scroll-content
        :class="[
          scrollContent ? 'overflow-y-auto' : 'flex flex-col overflow-hidden',
          { 'border border-n-strong': showContentBorder },
        ]"
      >
        <slot
          name="content"
          :hide="hide"
          :is-mobile="isMobile"
          :pin="pin"
          :is-pinned="isPinned"
          :has-pointer-rested="hasPointerRested"
        />
      </div>
    </div>
  </TeleportWithDirection>
</template>
