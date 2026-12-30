<script setup>
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import {
  useElementSize,
  useMutationObserver,
  useResizeObserver,
  useScroll,
  useEventListener,
} from '@vueuse/core';

const props = defineProps({ target: { type: Object, default: null } });
const SCROLLBAR_WIDTH = 6;
const MIN_THUMB_HEIGHT = 24;
const svg = ref(null);
const geometry = ref({ top: 0, height: 0, content: 0, x: 0 });
const hovered = ref(false);
const drag = ref(null);
const target = computed(() => props.target);
const { y, isScrolling } = useScroll(target, { idle: 800 });
const { height, width } = useElementSize(target);
const measure = () => {
  if (!target.value || !svg.value) return;
  const bounds = target.value.getBoundingClientRect();
  const hostBounds = svg.value.getBoundingClientRect();
  geometry.value = {
    top: bounds.top - hostBounds.top,
    height: target.value.clientHeight,
    content: target.value.scrollHeight,
    x:
      getComputedStyle(target.value).direction === 'rtl'
        ? bounds.left - hostBounds.left
        : bounds.right - hostBounds.left - SCROLLBAR_WIDTH,
  };
};
watch([target, height, width, y], () => nextTick(measure), { flush: 'post' });
onMounted(measure);
useResizeObserver([svg, () => target.value?.firstElementChild], measure);
useEventListener(window, 'resize', measure);
useMutationObserver(target, measure, {
  childList: true,
  subtree: true,
  characterData: true,
});
const thumbHeight = computed(() =>
  Math.min(
    geometry.value.height,
    Math.max(
      MIN_THUMB_HEIGHT,
      geometry.value.content > 0
        ? geometry.value.height ** 2 / geometry.value.content
        : 0
    )
  )
);
const travel = computed(() => geometry.value.height - thumbHeight.value);
const range = computed(() => geometry.value.content - geometry.value.height);
const thumbTop = computed(
  () =>
    geometry.value.top +
    (range.value > 0 ? (y.value / range.value) * travel.value : 0)
);
const startDrag = event => {
  if (event.button !== 0 || range.value <= 0 || travel.value <= 0) return;
  event.preventDefault();
  drag.value = { pointer: event.clientY, scroll: target.value.scrollTop };
  event.currentTarget.setPointerCapture(event.pointerId);
};
const moveDrag = event => {
  if (!drag.value || travel.value <= 0) return;
  target.value.scrollTop =
    drag.value.scroll +
    ((event.clientY - drag.value.pointer) / travel.value) * range.value;
};
const jumpTo = event => {
  if (event.button !== 0 || travel.value <= 0) return;
  event.preventDefault();
  const top = event.clientY - svg.value.getBoundingClientRect().top;
  target.value.scrollTop =
    ((top - geometry.value.top - thumbHeight.value / 2) / travel.value) *
    range.value;
  startDrag(event);
};
</script>

<template>
  <svg
    ref="svg"
    aria-hidden="true"
    focusable="false"
    class="absolute inset-0 z-10 pointer-events-none h-full w-full overflow-visible"
  >
    <rect
      v-if="range > 0"
      data-overlay-scrollbar-track
      :x="geometry.x"
      :y="geometry.top"
      :width="SCROLLBAR_WIDTH"
      :height="geometry.height"
      class="pointer-events-auto touch-none fill-transparent"
      @pointerenter="hovered = true"
      @pointerleave="hovered = false"
      @pointerdown="jumpTo"
      @pointermove="moveDrag"
      @pointerup="drag = null"
      @pointercancel="drag = null"
      @lostpointercapture="drag = null"
    />
    <rect
      v-if="range > 0"
      data-overlay-scrollbar
      :x="geometry.x"
      :y="thumbTop"
      :width="SCROLLBAR_WIDTH"
      :height="thumbHeight"
      rx="3"
      class="pointer-events-auto touch-none cursor-default fill-current text-n-slate-9 hover:text-n-slate-10"
      :class="isScrolling || hovered || drag ? 'opacity-100' : 'opacity-0'"
      @pointerenter="hovered = true"
      @pointerleave="hovered = false"
      @pointerdown="startDrag"
      @pointermove="moveDrag"
      @pointerup="drag = null"
      @pointercancel="drag = null"
      @lostpointercapture="drag = null"
    />
  </svg>
</template>
