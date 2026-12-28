<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

const props = defineProps({
  modelValue: { type: [Number, String, Array], default: '' },
  options: { type: Array, required: true },
  label: { type: String, required: true },
  fit: Boolean,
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
    chat-menu
    show-thumbnails
    :class="fit ? '!w-fit max-w-full' : ''"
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
        class="justify-between"
        :class="fit ? 'w-auto' : 'w-full'"
        :disabled="disabled"
        :aria-label="label"
        aria-haspopup="listbox"
        :aria-expanded="open"
        @click="toggle"
        @keydown.down.prevent="toggle"
      >
        <span class="flex min-w-0 items-center gap-2">
          <Icon
            v-if="selected[0]?.icon"
            :icon="selected[0].icon"
            class="size-4 shrink-0 text-n-slate-11"
          />
          <Avatar
            v-else-if="selected[0]?.thumbnail"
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
