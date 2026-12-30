<script setup>
import { ref } from 'vue';
import {
  useFloatingPanel,
  FLOATING_PANEL_CLASS,
} from 'dashboard/composables/useFloatingPanel';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const { trigger, positionOptions } = defineProps({
  positionOptions: { type: Object, default: () => ({}) },
  trigger: {
    type: Function,
    required: true,
  },
});
const emit = defineEmits(['escape']);

const menuRef = ref(null);
const panelRef = ref(null);
// Inside a native <dialog> (top layer) a menu on <body> would render underneath it.
const { teleportTarget } = useFloatingPanel(trigger, panelRef, ref(true), true);

const { fixedPosition } = useDropdownPosition(trigger, menuRef, true, {
  align: 'start',
  ...positionOptions,
});
</script>

<template>
  <TeleportWithDirection :to="teleportTarget">
    <div
      ref="panelRef"
      v-overlay-scrollbar
      data-dropdown-menu
      data-floating-panel
      class="overflow-y-auto border-0 p-0 bg-transparent"
      :class="[fixedPosition.class, FLOATING_PANEL_CLASS]"
      :style="fixedPosition.style"
      @keydown.esc="emit('escape', $event)"
    >
      <div ref="menuRef" class="[&>*]:!static">
        <slot />
      </div>
    </div>
  </TeleportWithDirection>
</template>
