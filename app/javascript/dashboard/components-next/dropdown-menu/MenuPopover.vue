<script setup>
import { computed, nextTick, ref } from 'vue';
import {
  useFloatingPanel,
  FLOATING_PANEL_CLASS,
  FLOATING_PANEL_MAX_HEIGHT,
  FLOATING_PANEL_Z_INDEX,
} from 'dashboard/composables/useFloatingPanel';
import { useEventListener, useElementSize } from '@vueuse/core';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';
import DropdownMenu from './DropdownMenu.vue';

const props = defineProps({
  showSectionDividers: { type: Boolean, default: false },
  chatMenu: { type: Boolean, default: false },
  menuItems: { type: Array, default: () => [] },
  menuSections: { type: Array, default: () => [] },
  showSearch: { type: Boolean, default: false },
  tallSearch: { type: Boolean, default: false },
  searchPlaceholder: { type: String, default: '' },
  maxHeight: { type: Number, default: FLOATING_PANEL_MAX_HEIGHT },
  panelClass: { type: String, default: 'w-56 max-w-[calc(100vw-2rem)]' },
  align: { type: String, default: 'end' },
  side: { type: String, default: 'bottom' },
  label: { type: String, default: '' },
  matchWidth: { type: Boolean, default: false },
  dismissible: { type: Boolean, default: true },
  restoreFocusOnSelect: { type: Boolean, default: true },
  // Menus where several options are marked in a row stay open after each one.
  closeOnSelect: { type: Boolean, default: true },
  // Tab leaves the menu and goes on from the trigger.
  closeOnTab: { type: Boolean, default: false },
});
const emit = defineEmits(['action', 'search']);
const open = defineModel('open', { type: Boolean, default: false });
const root = ref(null);
const trigger = ref(null);
const { width: triggerWidth } = useElementSize(
  computed(() => (props.matchWidth ? trigger.value : null))
);
const menu = ref(null);
const menuElement = computed(() => menu.value?.$el);
const { teleportTarget } = useFloatingPanel(trigger, menuElement, open, true);
const { fixedPosition } = useDropdownPosition(trigger, menuElement, open, {
  align: props.align,
  side: props.side,
});
const panelStyle = computed(() => ({
  ...fixedPosition.value.style,
  maxHeight: `${Math.max(0, Math.min(props.maxHeight, parseFloat(fixedPosition.value.style.maxHeight ?? props.maxHeight)))}px`,
  width: props.matchWidth ? `${triggerWidth.value}px` : undefined,
  zIndex: FLOATING_PANEL_Z_INDEX,
}));
const direction = computed(() =>
  open.value
    ? document.querySelector('#app[dir]')?.getAttribute('dir')
    : undefined
);
const focusTrigger = () =>
  trigger.value?.querySelector('button, input')?.focus({ preventScroll: true });
const close = async (restoreFocus = false) => {
  if (!props.dismissible) return;
  open.value = false;
  if (restoreFocus) {
    await nextTick();
    focusTrigger();
  }
};
const closeOutside = event => {
  if (!open.value) return;
  const path = event.composedPath();
  if (path.includes(root.value) || path.includes(menuElement.value)) return;
  close();
};
// Capture the pointer before a row or another trigger stops its click.
useEventListener(window, 'pointerdown', closeOutside, {
  capture: true,
  passive: true,
});
useEventListener(
  window,
  'click',
  event => {
    if (event.detail === 0) closeOutside(event);
  },
  { capture: true, passive: true }
);
const onAction = item => {
  emit('action', item);
  if (props.closeOnSelect) close(props.restoreFocusOnSelect);
};
const onFocusOut = async event => {
  // Native search focuses on mount, before the parent receives its menu ref.
  await nextTick();
  if (
    event.relatedTarget &&
    !root.value?.contains(event.relatedTarget) &&
    !menuElement.value?.contains(event.relatedTarget)
  )
    close();
};
const onKeydown = async event => {
  if (props.side === 'inline-end') {
    const isRTL =
      document.querySelector('#app[dir]')?.getAttribute('dir') === 'rtl';
    const opensRight = !isRTL;
    const openKey = opensRight ? 'ArrowRight' : 'ArrowLeft';
    const closeKey = opensRight ? 'ArrowLeft' : 'ArrowRight';
    if (event.key === closeKey && open.value) {
      event.preventDefault();
      event.stopPropagation();
      close(true);
      return;
    }
    if (event.key === openKey && !open.value) {
      event.preventDefault();
      event.stopPropagation();
      open.value = true;
      await nextTick();
      menuElement.value.querySelector('button:not(:disabled)')?.focus();
      return;
    }
  }
  if (event.key === 'Escape' && open.value) {
    event.preventDefault();
    event.stopPropagation();
    close(true);
    return;
  }
  if (event.key === 'Tab' && props.closeOnTab && open.value) {
    // The browser moves on from the trigger, so the focus goes there first.
    if (menuElement.value?.contains(event.target)) focusTrigger();
    close();
    return;
  }
  if (
    event.target.matches('input, textarea, select') &&
    !props.showSearch &&
    !trigger.value?.contains(event.target)
  )
    return;
  if (!['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) return;
  if (event.target.tagName === 'INPUT' && ['Home', 'End'].includes(event.key))
    return;
  event.preventDefault();
  event.stopPropagation();
  const wasOpen = open.value;
  open.value = true;
  await nextTick();
  const buttons = [
    ...menuElement.value.querySelectorAll(
      'button:not(:disabled), input[type="checkbox"]:not(:disabled)'
    ),
  ].filter(element => !element.closest('[inert]'));
  const current = wasOpen ? buttons.indexOf(event.target) : -1;
  let index;
  if (event.key === 'Home') index = 0;
  else if (event.key === 'End') index = buttons.length - 1;
  else if (current < 0)
    index = event.key === 'ArrowUp' ? buttons.length - 1 : 0;
  else
    index =
      (current + (event.key === 'ArrowDown' ? 1 : -1) + buttons.length) %
      buttons.length;
  buttons[index]?.focus({ preventScroll: true });
};
defineExpose({ close, menuElement });
</script>

<template>
  <div
    ref="root"
    class="relative min-w-0"
    @keydown="onKeydown"
    @focusout="onFocusOut"
  >
    <div ref="trigger" class="flex items-center">
      <slot name="trigger" :open="open" :toggle="() => (open = !open)" />
    </div>
    <Teleport :to="teleportTarget">
      <DropdownMenu
        v-if="open"
        ref="menu"
        data-menu-popover
        data-floating-panel
        role="dialog"
        :aria-label="label || undefined"
        :dir="direction"
        :menu-items="menuItems"
        :chat-menu="chatMenu"
        :menu-sections="menuSections"
        :show-search="showSearch"
        :tall-search="tallSearch"
        :search-placeholder="searchPlaceholder"
        :show-section-dividers="showSectionDividers"
        :class="[panelClass, FLOATING_PANEL_CLASS]"
        :style="panelStyle"
        portal
        @action="onAction"
        @search="emit('search', $event)"
        @keydown="onKeydown"
        @focusout="onFocusOut"
      >
        <template v-if="$slots['search-icon']" #search-icon>
          <slot name="search-icon" />
        </template>
        <template v-if="$slots.content" #content>
          <slot name="content" :close="close" />
        </template>
        <template v-if="$slots.label" #label="slotProps">
          <slot name="label" v-bind="slotProps" />
        </template>
        <template v-if="$slots.thumbnail" #thumbnail="slotProps">
          <slot name="thumbnail" v-bind="slotProps" />
        </template>
        <template #trailing-icon="slotProps">
          <slot name="trailing-icon" v-bind="slotProps">
            <span
              v-if="slotProps.item.isSelected"
              class="i-lucide-check size-[0.9375rem] text-n-brand shrink-0 ms-auto"
            />
          </slot>
        </template>
        <template v-if="$slots.footer" #footer>
          <slot name="footer" :close="close" />
        </template>
      </DropdownMenu>
    </Teleport>
  </div>
</template>
