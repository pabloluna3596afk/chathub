<script setup>
import { nextTick, ref } from 'vue';
import { useToggle } from '@vueuse/core';
import { useFloatingPanel } from 'dashboard/composables/useFloatingPanel';
import { vOnClickOutside } from '@vueuse/components';
import DropdownFloating from './DropdownFloating.vue';
import { provideDropdownContext, useDropdownTeleport } from './provider.js';

const props = defineProps({
  positionAnchor: { type: Function, default: null },
  positionOptions: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['close']);
const isOpen = ref(false);
const toggle = useToggle(isOpen);

const teleport = useDropdownTeleport();
const containerRef = ref(null);

// A getter, not a computed: consumers swap the trigger element as their state changes — a multi
// select trades its placeholder for a chips button once something is picked.
const getTrigger = () => containerRef.value?.firstElementChild ?? null;
const { isFloating } = useFloatingPanel(
  getTrigger,
  null,
  isOpen,
  () => teleport || Boolean(props.positionAnchor)
);

const closeMenu = () => {
  if (isOpen.value) {
    emit('close');
    toggle(false);
  }
};

const onEscape = async event => {
  if (!isOpen.value) return;
  event.preventDefault();
  event.stopPropagation();
  closeMenu();
  await nextTick();
  const trigger = getTrigger();
  const selector = 'button, a[href], input, [tabindex]';
  const focusTarget = trigger?.matches(selector)
    ? trigger
    : trigger?.querySelector(selector);
  focusTarget?.focus({ preventScroll: true });
};

// A teleported menu sits outside the container, so clicks inside it read as clicks outside.
const clickOutsideHandler = [
  closeMenu,
  { ignore: ['[data-dropdown-menu]', '[data-menu-popover]'] },
];
defineExpose({ close: closeMenu });

provideDropdownContext({
  isOpen,
  toggle,
  closeMenu,
});
</script>

<template>
  <div
    ref="containerRef"
    v-on-click-outside="clickOutsideHandler"
    class="relative space-y-2"
    @keydown.esc="onEscape"
  >
    <slot name="trigger" :is-open :toggle="() => toggle()" />
    <template v-if="isOpen">
      <DropdownFloating
        v-if="isFloating"
        :trigger="positionAnchor || getTrigger"
        :position-options="positionOptions"
        @escape="onEscape"
      >
        <slot />
      </DropdownFloating>
      <div v-else class="absolute">
        <slot />
      </div>
    </template>
  </div>
</template>
