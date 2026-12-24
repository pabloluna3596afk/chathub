<script setup>
import { computed, ref } from 'vue';
import {
  useEventListener,
  useResizeObserver,
  useTimeoutFn,
} from '@vueuse/core';

const props = defineProps({
  contentClass: { type: [String, Array, Object], default: '' },
  // An element that already scrolls (e.g. a virtual list). Only the floating
  // rail is drawn, inside a positioned parent; the target hides its own bar.
  target: { type: Object, default: null },
});

const viewport = ref(null);
const content = ref(null);
const rail = ref(null);
const scrollHeight = ref(0);
const scrolling = ref(false);
const SCROLLBAR_IDLE_DELAY = 800;
const scroller = computed(() => props.target || viewport.value);
const { start, stop } = useTimeoutFn(
  () => {
    scrolling.value = false;
  },
  SCROLLBAR_IDLE_DELAY,
  { immediate: false }
);

useResizeObserver(
  [scroller, content, () => props.target?.firstElementChild],
  () => {
    scrollHeight.value = scroller.value?.scrollHeight || 0;
  }
);
const sync = (source, target) => {
  if (target && target.scrollTop !== source.scrollTop) {
    target.scrollTop = source.scrollTop;
  }
  scrolling.value = true;
  start();
};
useEventListener(
  () => props.target,
  'scroll',
  event => sync(event.target, rail.value)
);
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
      class="no-scrollbar min-h-0 flex-1 overflow-y-auto overscroll-contain"
      data-overlay-scroll-content
      @scroll="sync($event.target, rail)"
    >
      <div ref="content" :class="contentClass"><slot /></div>
    </div>
    <div
      ref="rail"
      aria-hidden="true"
      tabindex="-1"
      class="absolute inset-y-0 end-0 z-10 w-1.5 overflow-y-scroll overflow-x-hidden text-crm-menu-text/40 dark:text-crm-menu-text-dark/50 [&::-webkit-scrollbar]:w-1.5 [&::-webkit-scrollbar-track]:bg-transparent [&::-webkit-scrollbar-thumb]:rounded-full [&::-webkit-scrollbar-thumb]:bg-current [@supports_not_selector(::-webkit-scrollbar)]:[scrollbar-width:thin] [scrollbar-color:currentColor_transparent]"
      :class="scrolling ? 'opacity-100' : 'pointer-events-none opacity-0'"
      @scroll="sync($event.target, scroller)"
      @pointerenter="stop"
      @pointerleave="start"
    >
      <!-- Intrinsic dimensions mirror the content without inline positioning. -->
      <svg width="1" :height="scrollHeight" aria-hidden="true" />
    </div>
  </div>
</template>
