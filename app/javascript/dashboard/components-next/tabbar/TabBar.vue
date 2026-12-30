<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useResizeObserver } from '@vueuse/core';

/**
 * Segmented switcher: the chosen option sits inside a track with a 2 px margin.
 * With `tabListLabel` it is a tab list; with `groupLabel`, a group of toggle buttons.
 */
const props = defineProps({
  fullWidth: { type: Boolean, default: false },
  initialActiveTab: {
    type: Number,
    default: 0,
  },
  tabListLabel: {
    type: String,
    default: '',
  },
  groupLabel: {
    type: String,
    default: '',
  },
  // sm: 28 px. md: 32 px, to line up with the inputs and buttons of its row.
  size: {
    type: String,
    default: 'sm',
    validator: value => ['sm', 'md'].includes(value),
  },
  tabs: {
    type: Array,
    required: true,
    validator: value => {
      return value.every(
        tab =>
          typeof tab.label === 'string' &&
          (tab.count ? typeof tab.count === 'number' : true)
      );
    },
  },
});

const emit = defineEmits(['tabChanged']);

const activeTab = computed(() => props.initialActiveTab);

const track = ref(null);
const tabRefs = ref([]);
const indicator = ref({ x: 0, width: 0 });
const isSliding = ref(false);

const activeElement = computed(() => tabRefs.value[activeTab.value]);

const indicatorStyle = computed(() => ({
  transform: `translateX(${indicator.value.x}px)`,
  width: `${indicator.value.width}px`,
}));

// Keeps the chosen option in sight when the track is wider than its space.
const revealActive = () => {
  const list = track.value;
  const tab = activeElement.value;
  if (!list || !tab || list.scrollWidth <= list.clientWidth) return;
  list.scrollLeft = tab.offsetLeft - (list.clientWidth - tab.offsetWidth) / 2;
};

const updateIndicator = () => {
  const { offsetLeft: x = 0, offsetWidth: width = 0 } =
    activeElement.value || {};
  if (x === indicator.value.x && width === indicator.value.width) return;
  indicator.value = { x, width };
  revealActive();
};

useResizeObserver([track, activeElement], updateIndicator);

// It only slides between two options: the first position, a resize or a new
// label are placed at once.
watch(
  () => props.initialActiveTab,
  async () => {
    await nextTick();
    isSliding.value = indicator.value.width > 0;
    updateIndicator();
  }
);

watch(() => props.tabs, updateIndicator, { flush: 'post' });

const selectTab = index => {
  emit('tabChanged', props.tabs[index]);
};

const onKeydown = (event, index) => {
  if (!props.tabListLabel) return;
  const offsets = { ArrowLeft: -1, ArrowRight: 1 };
  let nextIndex;
  if (event.key === 'Home') nextIndex = 0;
  else if (event.key === 'End') nextIndex = props.tabs.length - 1;
  else if (event.key in offsets) {
    nextIndex =
      (index + offsets[event.key] + props.tabs.length) % props.tabs.length;
  } else return;

  event.preventDefault();
  selectTab(nextIndex);
  tabRefs.value[nextIndex]?.focus();
};
</script>

<template>
  <div
    ref="track"
    :role="tabListLabel ? 'tablist' : groupLabel ? 'group' : undefined"
    :aria-label="tabListLabel || groupLabel || undefined"
    class="relative flex max-w-full items-center overflow-x-auto rounded-ctl bg-n-hover-strong p-0.5 dark:bg-n-hover no-scrollbar"
    :class="[
      fullWidth ? 'w-full' : 'w-fit',
      size === 'md' ? 'h-ctl' : 'h-7',
      { 'motion-safe:scroll-smooth': isSliding },
    ]"
  >
    <div
      v-show="indicator.width"
      class="pointer-events-none absolute inset-y-0.5 left-0 rounded-[0.3125rem] bg-ctl-raised shadow-ctl-raised dark:bg-ctl-raised-hover"
      :class="{
        'transition-[transform,width] duration-200 ease-out motion-reduce:transition-none':
          isSliding,
      }"
      :style="indicatorStyle"
      data-tab-indicator
      @transitionend="isSliding = false"
    />

    <button
      v-for="(tab, index) in tabs"
      :id="tab.id"
      :key="index"
      :ref="el => (tabRefs[index] = el)"
      type="button"
      :role="tabListLabel ? 'tab' : undefined"
      :aria-selected="tabListLabel ? activeTab === index : undefined"
      :aria-pressed="
        groupLabel && !tabListLabel ? activeTab === index : undefined
      "
      :aria-controls="tab.controls"
      :tabindex="tabListLabel ? (activeTab === index ? 0 : -1) : undefined"
      class="relative z-10 h-full truncate rounded-[0.3125rem] border-0 px-2.5 py-0 text-xs font-medium outline-1 -outline-offset-1 outline-transparent transition-colors duration-200 hover:text-n-ink focus-visible:outline-n-blue-9"
      :class="[
        fullWidth ? 'min-w-0 flex-1' : 'max-w-xs shrink-0',
        activeTab === index ? 'text-n-ink' : 'text-n-ink-2',
      ]"
      @click="selectTab(index)"
      @keydown="onKeydown($event, index)"
    >
      {{ tab.label }}
      <span
        v-if="tab.count || tab.showZero"
        class="ms-1 inline-flex min-w-4 items-center justify-center rounded bg-n-alpha-1 px-1 text-[0.6875rem] tabular-nums"
        >{{ tab.count }}</span
      >
      <span
        v-if="tab.attention"
        class="ms-1 inline-block size-1.5 rounded-full bg-n-amber-9"
        :aria-label="tab.attentionLabel"
      />
    </button>
  </div>
</template>
