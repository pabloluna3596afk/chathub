<script setup>
import { computed, ref, useTemplateRef, inject } from 'vue';
import { useWindowSize, useElementBounding } from '@vueuse/core';
import {
  CHAT_ACTION_MENU_CLASS,
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_LABEL_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';

const { subMenuAvailable } = defineProps({
  option: { type: Object, default: () => ({}) },
  subMenuAvailable: { type: Boolean, default: true },
});

const polished = inject('polishedConversationMenu', ref(false));
const menuRef = useTemplateRef('menuRef');
const submenuRef = useTemplateRef('submenuRef');
const isOpen = ref(false);
const isHovered = ref(false);
const showSubmenu = computed(() => isOpen.value || isHovered.value);
const { width: windowWidth, height: windowHeight } = useWindowSize();
const { top, bottom, left, right } = useElementBounding(menuRef);
const { width: submenuWidth, height: submenuHeight } =
  useElementBounding(submenuRef);
const VIEWPORT_MARGIN = 16;
const submenuPosition = computed(() => {
  const bottomLimit = windowHeight.value - VIEWPORT_MARGIN;
  const vertical =
    top.value + submenuHeight.value > bottomLimit ? 'bottom-0' : 'top-0';
  if (right.value + submenuWidth.value <= windowWidth.value - VIEWPORT_MARGIN) {
    return ['absolute', 'left-full', vertical];
  }
  if (left.value - submenuWidth.value >= VIEWPORT_MARGIN) {
    return ['absolute', 'right-full', vertical];
  }
  const fitsFromLeft =
    left.value + submenuWidth.value <= windowWidth.value - VIEWPORT_MARGIN;
  if (fitsFromLeft || right.value - submenuWidth.value >= VIEWPORT_MARGIN) {
    const horizontal = fitsFromLeft ? 'left-0' : 'right-0';
    if (bottom.value + submenuHeight.value <= bottomLimit) {
      return ['absolute', horizontal, 'top-full'];
    }
    if (top.value - submenuHeight.value >= VIEWPORT_MARGIN) {
      return ['absolute', horizontal, 'bottom-full'];
    }
  }
  return ['fixed', 'start-4', 'top-1/2', '-translate-y-1/2'];
});
const openOnHover = event => {
  if (event.pointerType === 'mouse') isHovered.value = true;
};

const toggleSubmenu = () => {
  if (!subMenuAvailable) return;
  menuRef.value?.focus({ preventScroll: true });
  isOpen.value = !isOpen.value;
};

const closeSubmenu = () => {
  menuRef.value?.focus({ preventScroll: true });
  isOpen.value = false;
  isHovered.value = false;
};
</script>

<template>
  <div
    ref="menuRef"
    role="button"
    tabindex="0"
    :aria-label="option.label"
    :aria-expanded="showSubmenu"
    class="relative focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-n-brand"
    :class="[
      polished
        ? [CHAT_ACTION_MENU_ROW_CLASS, CHAT_ACTION_MENU_NEUTRAL_CLASS]
        : 'text-n-slate-12 min-w-[12.5rem] w-full p-1 flex items-center h-7 [@media(hover:none)]:min-h-11 rounded-md bg-n-alpha-3/50 backdrop-blur-[100px] hover:bg-n-brand/10 cursor-pointer dark:hover:bg-n-solid-3',
      !subMenuAvailable ? 'opacity-50 cursor-not-allowed' : '',
    ]"
    @pointerenter="openOnHover"
    @pointerleave="isHovered = false"
    @click="toggleSubmenu"
    @keydown.enter.prevent.self="isOpen = !isOpen"
    @keydown.space.prevent.self="isOpen = !isOpen"
    @keydown.right.prevent.self="isOpen = true"
    @keydown.left.stop.prevent="closeSubmenu"
    @focusout="
      event => {
        if (!event.currentTarget.contains(event.relatedTarget)) isOpen = false;
      }
    "
  >
    <div class="flex items-center gap-2">
      <fluent-icon
        :icon="option.icon"
        :size="polished ? 15 : 14"
        :class="polished ? 'text-n-slate-11 flex-shrink-0' : ''"
      />
      <p
        :class="
          polished
            ? CHAT_ACTION_MENU_LABEL_CLASS
            : 'm-0 whitespace-nowrap text-xs'
        "
      >
        {{ option.label }}
      </p>
    </div>
    <fluent-icon
      icon="chevron-right"
      :size="polished ? 14 : 12"
      class="ms-auto shrink-0"
      :class="polished ? 'opacity-70' : ''"
    />
    <div
      v-if="subMenuAvailable && showSubmenu"
      ref="submenuRef"
      v-overlay-scrollbar
      class="submenu z-10 max-h-[min(20rem,calc(50dvh-1rem))] overflow-y-auto"
      :data-chat-submenu="polished || undefined"
      :class="[
        submenuPosition,
        polished
          ? [
              CHAT_ACTION_MENU_CLASS,
              '!min-w-0 [&_.menu-label]:whitespace-normal [&_.menu-label]:[overflow-wrap:anywhere]',
            ]
          : 'w-60 bg-n-alpha-3 backdrop-blur-[100px] p-1 shadow-lg rounded-md',
      ]"
      @click.stop
    >
      <slot />
    </div>
  </div>
</template>
