<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import { PANEL_CONTROL_CLASS } from '../panelStyles';

const props = defineProps({
  options: { type: Array, required: true },
  modelValue: { type: [String, Number], default: null },
  label: { type: String, required: true },
  placeholder: { type: String, default: '' },
  icon: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  search: { type: Boolean, default: false },
  hideLabel: { type: Boolean, default: false },
  add: { type: Boolean, default: false },
});
defineEmits(['update:modelValue']);
const { t } = useI18n();
const items = computed(() =>
  props.options.map(option => ({
    ...option,
    label: option.tag ? `${option.label} · ${option.tag}` : option.label,
    isSelected: option.value === props.modelValue,
  }))
);
const selected = computed(() =>
  items.value.find(item => item.value === props.modelValue)
);
</script>

<template>
  <div class="grid min-w-0 gap-1">
    <span
      v-if="!add && !hideLabel"
      class="text-[0.8125rem] leading-4 font-normal text-n-slate-11"
      >{{ label }}</span
    >
    <MenuPopover
      :menu-items="items"
      :label="label"
      :show-search="search"
      :search-placeholder="t('COMBOBOX.SEARCH_PLACEHOLDER')"
      panel-class=""
      align="start"
      chat-menu
      @action="$emit('update:modelValue', $event.value)"
    >
      <template #trigger="{ open, toggle }">
        <Button
          type="button"
          intent="secondary"
          size="sm"
          class="w-full"
          :class="PANEL_CONTROL_CLASS"
          :justify="add ? 'start' : 'between'"
          :label="
            selected?.label || placeholder || t('PANEL_BLOCKS.UNSELECTED')
          "
          :aria-label="label"
          :aria-expanded="open"
          aria-haspopup="dialog"
          :icon="icon || 'i-lucide-chevron-down'"
          :trailing-icon="!icon"
          :disabled="disabled"
          @click="toggle"
        />
      </template>
    </MenuPopover>
  </div>
</template>
