<script setup>
import { computed, ref, useTemplateRef, inject } from 'vue';
import { useWindowSize, useElementBounding } from '@vueuse/core';

defineProps({
  option: {
    type: Object,
    default: () => {},
  },
  subMenuAvailable: {
    type: Boolean,
    default: true,
  },
});

const polished = inject('polishedConversationMenu', ref(false));

const menuRef = useTemplateRef('menuRef');
const isOpen = ref(false);
const { width: windowWidth, height: windowHeight } = useWindowSize();
const { bottom, right } = useElementBounding(menuRef);

// Vertical position
const verticalPosition = computed(() => {
  const SUBMENU_HEIGHT = 240; // 15rem in pixels
  const spaceBelow = windowHeight.value - bottom.value;
  return spaceBelow < SUBMENU_HEIGHT ? 'bottom-0' : 'top-0';
});

// Horizontal position
const horizontalPosition = computed(() => {
  const SUBMENU_WIDTH = polished.value ? 256 : 240;
  const spaceRight = windowWidth.value - right.value;
  return spaceRight < SUBMENU_WIDTH ? 'right-full' : 'left-full';
});

const submenuPosition = computed(() => [
  verticalPosition.value,
  horizontalPosition.value,
]);
</script>

<template>
  <div
    ref="menuRef"
    role="button"
    tabindex="0"
    :aria-label="option.label"
    :aria-expanded="isOpen"
    class="text-n-slate-12 menu-with-submenu min-width-calc w-full p-1 flex items-center h-7 [@media(hover:none)]:min-h-11 rounded-md relative bg-n-alpha-3/50 backdrop-blur-[100px] justify-between hover:bg-n-brand/10 cursor-pointer dark:hover:bg-n-solid-3"
    :class="[
      !subMenuAvailable ? 'opacity-50 cursor-not-allowed' : '',
      polished
        ? '!h-8 !px-2.5 !py-1.5 !bg-transparent !backdrop-blur-none !rounded-lg hover:!bg-n-alpha-2'
        : '',
    ]"
    @click="isOpen = true"
    @keydown.enter.prevent.self="isOpen = !isOpen"
    @keydown.space.prevent.self="isOpen = !isOpen"
    @keydown.right.prevent.self="isOpen = true"
    @keydown.left.prevent="isOpen = false"
    @focusout="
      event => {
        if (!event.currentTarget.contains(event.relatedTarget)) isOpen = false;
      }
    "
  >
    <div class="flex items-center h-4">
      <fluent-icon
        :icon="option.icon"
        :size="polished ? 16 : 14"
        class="menu-icon"
      />
      <p class="my-0 mx-2 text-xs" :class="polished ? '!text-sm' : ''">
        {{ option.label }}
      </p>
    </div>
    <fluent-icon icon="chevron-right" size="12" />
    <div
      v-if="subMenuAvailable"
      class="submenu bg-n-alpha-3 backdrop-blur-[100px] p-1 shadow-lg rounded-md absolute hidden max-h-[15rem] overflow-y-auto overflow-x-hidden cursor-pointer"
      :class="[
        submenuPosition,
        isOpen ? '!block' : '',
        polished
          ? '!w-64 !bg-n-solid-2 !backdrop-blur-none !rounded-xl outline outline-1 outline-n-weak/50'
          : '',
      ]"
    >
      <slot />
    </div>
  </div>
</template>

<style scoped lang="scss">
.menu-with-submenu {
  min-width: calc(6.25rem * 2);

  &:hover {
    .submenu {
      @apply block;
    }
  }
}
</style>
