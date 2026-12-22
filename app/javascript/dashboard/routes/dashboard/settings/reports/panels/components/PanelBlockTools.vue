<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import PanelSelect from './PanelSelect.vue';
import { blockLayout } from '../panelWorkspace';

const props = defineProps({
  widget: { type: Object, required: true },
  first: { type: Boolean, default: false },
  last: { type: Boolean, default: false },
});
defineEmits(['move', 'resize', 'drag', 'dragend']);
const { t } = useI18n();
const sizes = computed(() =>
  [1, 2, 3, 4].map(value => ({ value, label: String(value) }))
);
const layout = computed(() => blockLayout(props.widget));
</script>

<template>
  <div
    class="flex flex-wrap items-end gap-1 border-b border-n-weak bg-n-alpha-1 p-2"
    role="group"
    :aria-label="t('PANEL_WORKSPACE.LAYOUT_FOR', { title: widget.title })"
  >
    <Button
      intent="tertiary"
      size="xs"
      class="min-h-11 min-w-11 md:min-h-6 md:min-w-6"
      icon="i-lucide-grip-vertical"
      draggable="true"
      :aria-label="t('PANEL_WORKSPACE.DRAG')"
      @dragstart="
        $event.dataTransfer.setData('text/plain', widget.id);
        $emit('drag', widget.id);
      "
      @dragend="$emit('dragend')"
    />
    <Button
      intent="tertiary"
      size="xs"
      class="min-h-11 min-w-11 md:min-h-6 md:min-w-6"
      icon="i-lucide-arrow-left"
      :aria-label="t('PANEL_WORKSPACE.MOVE_BEFORE')"
      :disabled="first"
      @click.stop="$emit('move', -1)"
    />
    <Button
      intent="tertiary"
      size="xs"
      class="min-h-11 min-w-11 md:min-h-6 md:min-w-6"
      icon="i-lucide-arrow-right"
      :aria-label="t('PANEL_WORKSPACE.MOVE_AFTER')"
      :disabled="last"
      @click.stop="$emit('move', 1)"
    />
    <PanelSelect
      class="w-14"
      :model-value="layout.width"
      :options="sizes"
      :label="t('PANEL_WORKSPACE.WIDTH')"
      @update:model-value="$emit('resize', { ...layout, width: $event })"
    />
    <PanelSelect
      class="w-14"
      :model-value="layout.height"
      :options="sizes"
      :label="t('PANEL_WORKSPACE.HEIGHT')"
      @update:model-value="$emit('resize', { ...layout, height: $event })"
    />
  </div>
</template>
