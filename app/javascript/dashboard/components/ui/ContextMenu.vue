<script setup>
import {
  computed,
  onMounted,
  nextTick,
  onUnmounted,
  useTemplateRef,
  inject,
  useId,
} from 'vue';
import {
  useWindowSize,
  useElementBounding,
  useScrollLock,
  onClickOutside,
  useEventListener,
} from '@vueuse/core';
import { showModal } from 'dashboard/helper/overlayFocus';

import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  x: { type: Number, default: 0 },
  y: { type: Number, default: 0 },
  preview: { type: Boolean, default: false },
  label: { type: String, default: '' },
});

const emit = defineEmits(['close']);

const elementToLock = inject('contextMenuElementTarget', null);

const menuRef = useTemplateRef('menuRef');
const mobileDialog = useTemplateRef('mobileDialog');
const historyKey = useId();
let closed = false;

const scrollLockElement = computed(() => {
  if (!elementToLock?.value) return null;
  return elementToLock.value?.$el;
});

const isLocked = useScrollLock(scrollLockElement);

const { width: windowWidth, height: windowHeight } = useWindowSize();
const { width: menuWidth, height: menuHeight } = useElementBounding(menuRef);

const calculatePosition = (x, y, menuW, menuH, windowW, windowH) => {
  const PADDING = 16;
  // Initial position
  let left = x;
  let top = y;
  // Boundary checks
  const isOverflowingRight = left + menuW > windowW - PADDING;
  const isOverflowingBottom = top + menuH > windowH - PADDING;
  // Adjust position if overflowing
  if (isOverflowingRight) left = windowW - menuW - PADDING;
  if (isOverflowingBottom) top = windowH - menuH - PADDING;
  return {
    left: Math.max(PADDING, left),
    top: Math.max(PADDING, top),
  };
};

const position = computed(() => {
  if (!menuRef.value) return { top: `${props.y}px`, left: `${props.x}px` };

  const { left, top } = calculatePosition(
    props.x,
    props.y,
    menuWidth.value,
    menuHeight.value,
    windowWidth.value,
    windowHeight.value
  );

  return {
    top: `${top}px`,
    left: `${left}px`,
  };
});

onMounted(() => {
  isLocked.value = true;
  if (props.preview) {
    window.history.pushState(
      { ...window.history.state, conversationPreview: historyKey },
      ''
    );
    showModal(mobileDialog.value);
  }
  nextTick(() => {
    const first = props.preview
      ? menuRef.value?.querySelector('[role="button"], button')
      : null;
    (first || menuRef.value)?.focus();
  });
});

const handleClose = (closeHistory = true) => {
  if (closed) return Promise.resolve();
  closed = true;
  let navigation = Promise.resolve();
  if (
    props.preview &&
    closeHistory &&
    window.history.state?.conversationPreview === historyKey
  ) {
    navigation = new Promise(resolve => {
      window.addEventListener('popstate', resolve, { once: true });
    });
    window.history.back();
  }
  mobileDialog.value?.close();
  isLocked.value = false;
  emit('close');
  return navigation;
};
defineExpose({ close: handleClose });
useEventListener(window, 'popstate', () => {
  if (props.preview) handleClose(false);
});

onClickOutside(menuRef, handleClose);

const handleKeydown = event => {
  if (event.key === 'Escape') {
    event.preventDefault();
    event.stopPropagation();
    handleClose();
    return;
  }
  if (event.target.matches('input, textarea')) return;
  const keys = ['ArrowDown', 'ArrowUp', 'Home', 'End'];
  if (!keys.includes(event.key)) return;
  const items = [
    ...menuRef.value.querySelectorAll(
      'button:not(:disabled), [role="button"][tabindex="0"]'
    ),
  ].filter(item => item.getClientRects().length);
  if (!items.length) return;
  event.preventDefault();
  const index = items.indexOf(document.activeElement);
  const next = {
    Home: 0,
    End: items.length - 1,
    ArrowDown: (index + 1) % items.length,
    ArrowUp: (index - 1 + items.length) % items.length,
  };
  items[next[event.key]].focus();
};

const handleFocusOut = async event => {
  if (menuRef.value?.contains(event.relatedTarget)) return;
  if (!event.relatedTarget) {
    // Replacing a focused action with a search field briefly blurs to the body.
    await nextTick();
    if (menuRef.value?.contains(document.activeElement)) return;
  }
  handleClose();
};

onUnmounted(() => {
  isLocked.value = false;
  if (
    props.preview &&
    !closed &&
    window.history.state?.conversationPreview === historyKey
  )
    window.history.back();
});
</script>

<template>
  <TeleportWithDirection to="body">
    <dialog
      v-if="preview"
      ref="mobileDialog"
      :aria-label="label"
      class="fixed inset-0 m-0 h-dvh max-h-none w-screen max-w-none border-0 bg-transparent p-4 pt-[max(1rem,env(safe-area-inset-top))] pb-[max(1rem,env(safe-area-inset-bottom))] outline-none backdrop:bg-n-black/30 backdrop:backdrop-blur-[0.4375rem] open:flex open:items-center open:justify-center"
      @cancel.prevent="handleClose()"
      @click.self="handleClose()"
    >
      <div
        ref="menuRef"
        class="grid max-h-full w-full max-w-[21.25rem] grid-rows-[minmax(0,1fr)_auto] gap-2 outline-none"
        tabindex="0"
        @focusout="handleFocusOut"
        @keydown="handleKeydown"
      >
        <slot name="preview" />
        <div class="w-max max-w-full"><slot /></div>
      </div>
    </dialog>
    <div
      v-else
      ref="menuRef"
      v-overlay-scrollbar
      class="fixed max-h-[calc(100dvh-2rem)] max-w-[calc(100vw-2rem)] outline-none z-[9999] max-md:overflow-y-auto max-md:has-[.submenu.absolute]:!overflow-visible"
      :style="position"
      tabindex="0"
      @focusout="handleFocusOut"
      @keydown="handleKeydown"
    >
      <slot />
    </div>
  </TeleportWithDirection>
</template>
