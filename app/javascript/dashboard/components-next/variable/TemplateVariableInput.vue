<script setup>
import Input from 'dashboard/components-next/input/Input.vue';
import VariablePicker from 'dashboard/components-next/variable-picker/VariablePicker.vue';

defineProps({
  modelValue: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  message: { type: String, default: '' },
  surface: { type: String, default: 'message' },
  filter: { type: Function, default: () => true },
  compact: { type: Boolean, default: false },
});
const emit = defineEmits(['update:modelValue', 'select']);
</script>

<template>
  <Input
    :model-value="modelValue"
    :placeholder="placeholder"
    :message="message"
    :custom-input-class="
      compact
        ? '!flex-none !min-h-11 !pe-12 sm:!min-h-8 sm:!h-8 sm:!pe-9'
        : '!flex-none !min-h-11 !pe-12 sm:!min-h-10 sm:!pe-11'
    "
    @update:model-value="emit('update:modelValue', $event)"
  >
    <template #prefix>
      <VariablePicker
        presentation="insert"
        :show-label="false"
        :surface="surface"
        :filter="filter"
        :placeholder="$t('VARIABLES.INSERT_IN_FIELD')"
        :title="$t('VARIABLES.INSERT_IN_FIELD')"
        class="absolute end-0 top-0 !w-11 [&_button[aria-haspopup=listbox]]:!size-11"
        :class="
          compact
            ? 'sm:!w-8 sm:[&_button[aria-haspopup=listbox]]:!size-8'
            : 'sm:!w-10 sm:[&_button[aria-haspopup=listbox]]:!size-10'
        "
        @select="emit('select', $event)"
      />
    </template>
  </Input>
</template>
