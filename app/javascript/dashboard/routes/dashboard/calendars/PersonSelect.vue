<script setup>
import { computed } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

const props = defineProps({
  modelValue: { type: [Number, String, Array], default: '' },
  options: { type: Array, required: true },
  label: { type: String, required: true },
  multiple: Boolean,
  disabled: Boolean,
});
const emit = defineEmits(['update:modelValue']);
const selected = computed(() =>
  props.options.filter(item =>
    (Array.isArray(props.modelValue)
      ? props.modelValue
      : [props.modelValue]
    ).includes(item.value)
  )
);
</script>

<template>
  <ComboBox
    show-thumbnails
    :model-value="modelValue"
    :options="options"
    :multiple="multiple"
    :allow-deselect="multiple"
    :aria-label="label"
    :disabled="disabled"
    compact-rows
    @update:model-value="emit('update:modelValue', $event)"
  >
    <template #trigger="{ toggle, open }">
      <Button
        type="button"
        intent="secondary"
        class="w-full justify-between"
        :disabled="disabled"
        :aria-label="label"
        aria-haspopup="listbox"
        :aria-expanded="open"
        @click="toggle"
        @keydown.down.prevent="toggle"
      >
        <span class="flex min-w-0 items-center gap-2">
          <Avatar
            v-if="selected[0]?.thumbnail"
            :name="selected[0].thumbnail.name"
            :src="selected[0].thumbnail.src || ''"
            :size="22"
            rounded-full
          />
          <span class="truncate">{{
            selected.map(item => item.label).join(', ') || label
          }}</span>
        </span>
        <span
          class="i-lucide-chevron-down size-3.5 shrink-0"
          aria-hidden="true"
        />
      </Button>
    </template>
  </ComboBox>
</template>
