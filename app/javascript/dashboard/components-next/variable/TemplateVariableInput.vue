<script setup>
import { ref } from 'vue';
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
defineOptions({ inheritAttrs: false });
const wrapper = ref(null);
const focusInput = () => wrapper.value.querySelector('input').focus();
</script>

<template>
  <div
    ref="wrapper"
    :class="[$attrs.class, { 'text-ctl': compact }]"
    class="relative min-w-0 before:absolute before:inset-x-0 before:-inset-y-1.5 before:content-['']"
    @pointerdown.self.prevent="focusInput"
  >
    <Input
      v-bind="$attrs"
      :model-value="modelValue"
      :placeholder="placeholder"
      :message="message"
      custom-input-class="!flex-none !min-h-8 !h-8 !pe-9"
      class="relative"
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
          class="absolute end-0 top-0 !w-8 z-10 [&_button[aria-haspopup=listbox]]:!size-8 [&_button[aria-haspopup=listbox]]:relative [&_button[aria-haspopup=listbox]]:before:absolute [&_button[aria-haspopup=listbox]]:before:-inset-1.5 [&_button[aria-haspopup=listbox]]:before:content-['']"
          @select="emit('select', $event)"
        />
      </template>
    </Input>
  </div>
</template>
