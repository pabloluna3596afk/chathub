<script setup>
import { computed } from 'vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import { useFontSize } from 'dashboard/composables/useFontSize';

const props = defineProps({
  value: {
    type: String,
    default: 'default',
  },
  label: {
    type: String,
    default: '',
  },
  description: {
    type: String,
    default: '',
  },
});

const emit = defineEmits(['change']);

const { fontSizeOptions } = useFontSize();

const selectedValue = computed({
  get: () => props.value,
  set: value => {
    emit('change', value);
  },
});
</script>

<template>
  <div class="flex gap-2 justify-between w-full items-start">
    <div>
      <label class="text-n-gray-12 font-medium leading-6 text-sm">
        {{ label }}
      </label>
      <p class="text-n-gray-11">
        {{ description }}
      </p>
    </div>
    <div class="w-40 shrink-0 sm:w-56">
      <ComboBox
        v-model="selectedValue"
        :options="fontSizeOptions"
        :aria-label="label"
        :allow-deselect="false"
        size="sm"
        menu-min-width="12rem"
      />
    </div>
  </div>
</template>
