<script setup>
import { computed, ref } from 'vue';
import OverlayScrollbar from './scrollbar/OverlayScrollbar.vue';

const props = defineProps({
  contentClass: { type: [String, Array, Object], default: 'pe-3' },
  // An element that already scrolls (e.g. a virtual list). Only the floating
  // rail is drawn, inside a positioned parent; the target hides its own bar.
  target: { type: Object, default: null },
});

const viewport = ref(null);
const scroller = computed(() => props.target || viewport.value);
defineExpose({
  scrollTo: options => scroller.value?.scrollTo(options),
  viewport: scroller,
});
</script>

<template>
  <div :class="target ? 'contents' : 'relative flex min-h-0 flex-col'">
    <div
      v-if="!target"
      ref="viewport"
      tabindex="0"
      class="no-scrollbar min-h-0 flex-1 overflow-y-auto overscroll-contain"
      data-overlay-scroll-content
    >
      <div :class="contentClass"><slot /></div>
    </div>
    <OverlayScrollbar :target="scroller" />
  </div>
</template>
