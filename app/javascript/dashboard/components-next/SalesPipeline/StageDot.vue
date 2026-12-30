<script setup>
import { computed } from 'vue';
const props = defineProps({ color: { type: String, default: 'slate' } });
const colors = {
  slate: 'bg-n-slate-10',
  blue: 'bg-n-blue-10',
  iris: 'bg-n-iris-10',
  amber: 'bg-n-amber-10',
  teal: 'bg-n-teal-10',
  ruby: 'bg-n-ruby-10',
};
const dotClasses = computed(() => [
  'size-2 rounded-full',
  colors[props.color] || colors.slate,
]);
</script>

<template>
  <span
    class="inline-flex size-[0.9375rem] shrink-0 items-center justify-center"
    aria-hidden="true"
    ><span :class="dotClasses"
  /></span>
</template>
