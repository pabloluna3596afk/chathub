<script setup>
import { ref } from 'vue';
import { useToggle, useEventListener } from '@vueuse/core';
import { useFloatingPanel } from 'dashboard/composables/useFloatingPanel';
import { vOnClickOutside } from '@vueuse/components';
import DropdownFloating from './DropdownFloating.vue';
import { provideDropdownContext, useDropdownTeleport } from './provider.js';

const emit = defineEmits(['close']);
const isOpen = ref(false);
const toggle = useToggle(isOpen);

const teleport = useDropdownTeleport();
const containerRef = ref(null);

// A getter, not a computed: consumers swap the trigger element as their state changes — a multi
// select trades its placeholder for a chips button once something is picked.
const getTrigger = () => containerRef.value?.firstElementChild ?? null;
const floatingMenu = ref(null);
const { isFloating } = useFloatingPanel(getTrigger, null, isOpen, teleport);

const closeMenu = () => {
  if (isOpen.value) {
    emit('close');
    toggle(false);
  }
};
useEventListener(
  window,
  'keydown',
  event => {
    if (!isOpen.value || event.key !== 'Escape') return;
    if (
      !containerRef.value.contains(event.target) &&
      !floatingMenu.value?.element?.contains(event.target)
    )
      return;
    event.preventDefault();
    event.stopPropagation();
    closeMenu();
    getTrigger()?.focus({ preventScroll: true });
  },
  { capture: true }
);

// A teleported menu sits outside the container, so clicks inside it read as clicks outside.
const clickOutsideHandler = [closeMenu, { ignore: ['[data-dropdown-menu]'] }];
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
  >
    <slot name="trigger" :is-open :toggle="() => toggle()" />
    <template v-if="isOpen">
      <DropdownFloating
        v-if="isFloating"
        ref="floatingMenu"
        :trigger="getTrigger"
      >
        <slot />
      </DropdownFloating>
      <div v-else class="absolute">
        <slot />
      </div>
    </template>
  </div>
</template>
