<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import PanelBlockTools from './PanelBlockTools.vue';
import BlockLiveCard from './BlockLiveCard.vue';
import { blockLayout } from '../panelWorkspace';

const props = defineProps({
  widgets: { type: Array, required: true },
  selectedId: { type: String, default: null },
  editing: { type: Boolean, default: false },
  commonContext: { type: Object, required: true },
  panelContext: { type: Object, required: true },
  calculations: { type: Map, required: true },
  catalog: { type: Object, required: true },
  savedPanelId: { type: [String, Number], default: null },
  overrides: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['select', 'move', 'resize', 'context']);
const { t } = useI18n();
const selectedWidget = computed(() =>
  props.widgets.find(widget => widget.id === props.selectedId)
);
const selectedIndex = computed(() =>
  props.widgets.indexOf(selectedWidget.value)
);
const page = ref(0);
const PAGE_SIZE = 12;
const WIDTH_CLASSES = {
  1: '',
  2: '[@container(min-width:30rem)]:col-span-2',
  3: '[@container(min-width:30rem)]:col-span-2 [@container(min-width:60rem)]:col-span-3',
  4: '[@container(min-width:30rem)]:col-span-2 [@container(min-width:60rem)]:col-span-4',
};
const HEIGHT_CLASSES = {
  1: 'md:min-h-36',
  2: 'md:min-h-72',
  3: 'md:min-h-[27rem]',
  4: 'md:min-h-[36rem]',
};
const pages = computed(() =>
  Math.max(1, Math.ceil(props.widgets.length / PAGE_SIZE))
);
const pageWidgets = computed(() =>
  props.widgets.slice(page.value * PAGE_SIZE, (page.value + 1) * PAGE_SIZE)
);
watch(
  selectedIndex,
  index => {
    if (index >= 0) page.value = Math.floor(index / PAGE_SIZE);
  },
  { immediate: true }
);
watch(pages, count => {
  page.value = Math.min(page.value, count - 1);
});
const grid = ref(null);
const dragging = ref(null);
const resizing = ref(null);
const move = (id, offset) => {
  const index = props.widgets.findIndex(widget => widget.id === id);
  const target = props.widgets[index + offset];
  if (target) emit('move', id, target.id);
};
const startResize = (event, widget) => {
  event.preventDefault();
  event.currentTarget.setPointerCapture(event.pointerId);
  resizing.value = {
    id: widget.id,
    x: event.clientX,
    y: event.clientY,
    ...blockLayout(widget),
  };
};
const pointerResize = event => {
  if (!resizing.value) return;
  const start = resizing.value;
  const columns = getComputedStyle(grid.value).gridTemplateColumns.split(
    ' '
  ).length;
  const columnWidth = grid.value.clientWidth / columns;
  const clamp = value => Math.max(1, Math.min(4, value));
  emit('resize', start.id, {
    width: clamp(
      start.width + Math.round((event.clientX - start.x) / columnWidth)
    ),
    height: clamp(start.height + Math.round((event.clientY - start.y) / 144)),
  });
};
const drop = target => {
  if (dragging.value) emit('move', dragging.value, target);
  dragging.value = null;
};
</script>

<template>
  <section class="grid min-w-0 gap-3 [container-type:inline-size]">
    <div
      ref="grid"
      class="grid min-w-0 grid-cols-1 content-start items-start gap-3 [@container(min-width:30rem)]:grid-cols-2 [@container(min-width:60rem)]:grid-cols-4"
      data-testid="panel-canvas"
    >
      <div
        v-for="widget in pageWidgets"
        :key="widget.id"
        v-memo="[
          widget,
          editing && selectedId === widget.id,
          editing,
          widget.filter_scope === 'custom' ? commonContext : panelContext,
          calculations,
          catalog,
          savedPanelId,
          overrides,
        ]"
        :class="[
          WIDTH_CLASSES[blockLayout(widget).width],
          widget.block.kind !== 'text' &&
            HEIGHT_CLASSES[blockLayout(widget).height],
          editing && selectedId === widget.id
            ? 'border-n-brand ring-1 ring-n-brand'
            : 'border-n-weak',
        ]"
        class="flex min-w-0 flex-col rounded-xl border bg-n-solid-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        :data-width="blockLayout(widget).width"
        :tabindex="editing ? 0 : undefined"
        :aria-label="widget.title"
        :data-canvas-block="widget.id"
        @click="editing && $emit('select', widget)"
        @keydown.enter.self="editing && $emit('select', widget)"
        @dragover.prevent
        @drop.prevent="drop(widget.id)"
      >
        <PanelBlockTools
          v-if="editing && selectedId === widget.id"
          :widget="widget"
          :first="selectedIndex === 0"
          :last="selectedIndex === widgets.length - 1"
          @move="move(widget.id, $event)"
          @resize="$emit('resize', widget.id, $event)"
          @drag="dragging = $event"
          @dragend="dragging = null"
        />
        <BlockLiveCard
          class="h-auto flex-1 [&_article]:flex-1 [&_article]:border-0 [&_article]:bg-transparent"
          :widget="widget"
          :definition="
            widget.filter_scope === 'custom' ? commonContext : panelContext
          "
          :calculations="calculations"
          :editing="editing"
          :selected="editing && selectedId === widget.id"
          :catalog="catalog"
          :saved-panel-id="savedPanelId"
          :overrides="widget.filter_scope === 'custom' ? {} : overrides"
          @context="$emit('context', $event)"
          @select="editing && $emit('select', widget)"
        />
        <div
          v-if="editing && selectedId === widget.id"
          class="hidden justify-end px-2 pb-2 md:flex"
        >
          <button
            type="button"
            class="size-7 shrink-0 cursor-nwse-resize touch-none rounded bg-n-alpha-2 text-n-slate-11 focus-visible:outline focus-visible:outline-n-brand"
            :aria-label="t('PANEL_WORKSPACE.RESIZE')"
            @pointerdown="startResize($event, widget)"
            @pointermove="pointerResize"
            @pointerup="resizing = null"
            @pointercancel="resizing = null"
          >
            <span class="i-lucide-move-diagonal-2 inline-block size-4" />
          </button>
        </div>
      </div>
    </div>
    <nav
      v-if="pages > 1"
      class="flex flex-wrap items-center justify-center gap-3"
      :aria-label="t('PANEL_WORKSPACE.BLOCK_PAGES')"
    >
      <Button
        intent="secondary"
        size="sm"
        :label="t('PANEL_WORKSPACE.PREVIOUS')"
        :disabled="page === 0"
        @click="page--"
      />
      <span class="text-sm text-n-slate-11" role="status">{{
        t('PANEL_WORKSPACE.PAGE', { page: page + 1, total: pages })
      }}</span>
      <Button
        intent="secondary"
        size="sm"
        :label="t('PANEL_WORKSPACE.NEXT')"
        :disabled="page + 1 >= pages"
        @click="page++"
      />
    </nav>
  </section>
</template>
