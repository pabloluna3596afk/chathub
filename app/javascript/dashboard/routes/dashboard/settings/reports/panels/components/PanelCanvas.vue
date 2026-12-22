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
  <section class="panel-workspace grid min-w-0 gap-3">
    <div
      ref="grid"
      class="panel-workspace-canvas grid min-w-0 grid-cols-1 content-start gap-3"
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
        :class="{
          'panel-workspace-text': widget.block.kind === 'text',
          'border-n-brand ring-1 ring-n-brand':
            editing && selectedId === widget.id,
          'border-n-weak': !editing || selectedId !== widget.id,
        }"
        class="panel-workspace-block min-w-0 rounded-xl border bg-n-solid-1 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
        :data-width="blockLayout(widget).width"
        :style="{
          '--block-width': blockLayout(widget).width,
          '--block-height': blockLayout(widget).height,
        }"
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
          class="panel-workspace-card"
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

<style scoped>
.panel-workspace {
  container-type: inline-size;
}
.panel-workspace-canvas {
  --canvas-columns: 1;
  grid-template-columns: repeat(var(--canvas-columns), minmax(0, 1fr));
}
.panel-workspace-block {
  display: flex;
  flex-direction: column;
}
.panel-workspace-card {
  flex: 1;
  height: auto;
}
.panel-workspace-card :deep(article) {
  flex: 1;
  border: 0;
  background: transparent;
  border-radius: 0.75rem;
}
.panel-workspace-text {
  min-height: auto;
}
@media (min-width: 768px) {
  .panel-workspace-block:not(.panel-workspace-text) {
    min-height: calc(var(--block-height) * 9rem);
  }
}
@container (min-width: 30rem) {
  .panel-workspace-canvas {
    --canvas-columns: 2;
  }
  .panel-workspace-block[data-width='2'],
  .panel-workspace-block[data-width='3'],
  .panel-workspace-block[data-width='4'] {
    grid-column: span 2;
  }
}
@container (min-width: 60rem) {
  .panel-workspace-canvas {
    --canvas-columns: 4;
  }
  .panel-workspace-block[data-width='3'] {
    grid-column: span 3;
  }
  .panel-workspace-block[data-width='4'] {
    grid-column: span 4;
  }
}
</style>
