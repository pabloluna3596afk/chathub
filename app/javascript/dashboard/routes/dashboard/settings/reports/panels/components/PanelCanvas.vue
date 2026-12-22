<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import PanelSelect from './PanelSelect.vue';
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
const sizes = computed(() =>
  [1, 2, 3, 4].map(value => ({ value, label: String(value) }))
);
const move = (id, offset) => {
  const index = props.widgets.findIndex(widget => widget.id === id);
  const target = props.widgets[index + offset];
  if (target) emit('move', id, target.id);
};
const resize = (widget, key, value) =>
  emit('resize', widget.id, { ...blockLayout(widget), [key]: value });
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
  const columnWidth = grid.value.clientWidth / 4;
  const clamp = value => Math.max(1, Math.min(4, value));
  emit('resize', start.id, {
    width: clamp(
      start.width + Math.round((event.clientX - start.x) / columnWidth)
    ),
    height: clamp(start.height + Math.round((event.clientY - start.y) / 268)),
  });
};
const drop = target => {
  if (dragging.value) emit('move', dragging.value, target);
  dragging.value = null;
};
</script>

<template>
  <section class="grid min-w-0 gap-3">
    <div
      v-if="editing && selectedWidget"
      class="mb-2 flex flex-wrap items-end gap-1 rounded-lg border border-n-weak bg-n-solid-1 p-2"
      :aria-label="t('PANEL_WORKSPACE.LAYOUT')"
    >
      <Button
        intent="tertiary"
        size="sm"
        icon="i-lucide-grip-vertical"
        draggable="true"
        :aria-label="t('PANEL_WORKSPACE.DRAG')"
        @dragstart="
          dragging = selectedWidget.id;
          $event.dataTransfer.setData('text/plain', selectedWidget.id);
        "
        @dragend="dragging = null"
      />
      <Button
        intent="tertiary"
        size="sm"
        icon="i-lucide-arrow-left"
        :aria-label="t('PANEL_WORKSPACE.MOVE_BEFORE')"
        :disabled="selectedIndex === 0"
        @click.stop="move(selectedWidget.id, -1)"
      />
      <Button
        intent="tertiary"
        size="sm"
        icon="i-lucide-arrow-right"
        :aria-label="t('PANEL_WORKSPACE.MOVE_AFTER')"
        :disabled="selectedIndex === widgets.length - 1"
        @click.stop="move(selectedWidget.id, 1)"
      />
      <PanelSelect
        class="w-20"
        :model-value="blockLayout(selectedWidget).width"
        :options="sizes"
        :label="t('PANEL_WORKSPACE.WIDTH')"
        @update:model-value="resize(selectedWidget, 'width', $event)"
      />
      <PanelSelect
        class="w-20"
        :model-value="blockLayout(selectedWidget).height"
        :options="sizes"
        :label="t('PANEL_WORKSPACE.HEIGHT')"
        @update:model-value="resize(selectedWidget, 'height', $event)"
      />
    </div>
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
          'panel-workspace-text':
            widget.block.kind === 'text' && blockLayout(widget).height === 1,
        }"
        class="panel-workspace-block relative min-w-0 rounded-xl focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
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
        <button
          v-if="editing && selectedId === widget.id"
          type="button"
          class="absolute bottom-1 right-1 hidden size-7 cursor-nwse-resize touch-none rounded bg-n-alpha-2 text-n-slate-11 md:block"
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
.panel-workspace-card {
  height: 100%;
  min-height: 0;
}
.panel-workspace-block {
  height: 16rem;
}
.panel-workspace-text {
  height: 3rem !important;
}
@media (min-width: 768px) {
  .panel-workspace-canvas {
    grid-template-columns: repeat(4, minmax(0, 1fr));
  }
  .panel-workspace-block {
    grid-column: span var(--block-width);
    height: calc(var(--block-height) * 16.75rem);
  }
}
</style>
