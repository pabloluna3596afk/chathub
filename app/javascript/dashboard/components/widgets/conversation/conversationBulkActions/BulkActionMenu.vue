<script setup>
import { nextTick } from 'vue';
import DropdownFloating from 'next/dropdown-menu/base/DropdownFloating.vue';

const props = defineProps({
  show: { type: Boolean, default: false },
  compact: { type: Boolean, default: false },
  trigger: { type: Function, required: true },
});
const emit = defineEmits(['dismiss']);
const dismiss = async () => {
  emit('dismiss');
  await nextTick();
  props.trigger()?.querySelector('button')?.focus({ preventScroll: true });
};
</script>

<template>
  <DropdownFloating v-if="compact && show" :trigger="trigger">
    <div @keydown.esc.stop="dismiss"><slot /></div>
  </DropdownFloating>
  <Transition
    v-else-if="!compact"
    enter-active-class="transition-all duration-150 ease-out"
    enter-from-class="opacity-0 scale-95"
    enter-to-class="opacity-100 scale-100"
    leave-active-class="transition-all duration-100 ease-in"
    leave-from-class="opacity-100 scale-100"
    leave-to-class="opacity-0 scale-95"
  >
    <slot v-if="show" />
  </Transition>
</template>
