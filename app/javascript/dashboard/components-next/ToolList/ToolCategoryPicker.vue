<script setup>
import { computed, ref, inject } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';

import {
  CHAT_ACTION_MENU_ROW_CLASS,
  CHAT_ACTION_MENU_NEUTRAL_CLASS,
} from 'dashboard/helper/chatActionMenu';

const props = defineProps({
  inlineClear: { type: Boolean, default: false },
  modelValue: { type: String, default: '' },
  categories: { type: Array, default: () => [] },
  label: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  createLabel: { type: String, default: 'Create' },
  clearLabel: { type: String, default: 'Clear category' },
});
const emit = defineEmits(['update:modelValue', 'create']);

const compactActionMenu = inject('compactActionMenu', false);

const query = ref('');
const normalize = value =>
  value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
    .replace(/\s+/g, ' ')
    .toLocaleLowerCase();
const matchingCategories = computed(() =>
  props.categories.filter(name =>
    normalize(name).includes(normalize(query.value))
  )
);
const options = computed(() =>
  matchingCategories.value.map(name => ({ value: name, label: name }))
);
const hasExactMatch = computed(() =>
  props.categories.some(name => normalize(name) === normalize(query.value))
);
const createCategory = () => {
  const cleaned = query.value.trim().replace(/\s+/g, ' ');
  if (
    !cleaned ||
    props.categories.some(name => normalize(name) === normalize(cleaned))
  )
    return;
  emit('create', cleaned);
  emit('update:modelValue', cleaned);
};
const onSearch = value => {
  query.value = value;
  const match = props.categories.find(
    name => normalize(name) === normalize(value)
  );
  if (match) emit('update:modelValue', match);
};
</script>

<template>
  <div class="relative flex min-w-0 flex-col gap-2">
    <div
      v-if="inlineClear"
      class="flex min-h-6 items-center justify-between gap-2"
    >
      <span class="text-heading-3 text-n-slate-12">{{ label }}</span>
      <Button
        v-if="modelValue"
        type="button"
        intent="tertiary"
        size="xs"
        icon="i-lucide-x"
        :aria-label="clearLabel"
        :title="clearLabel"
        @click="emit('update:modelValue', '')"
      />
    </div>
    <ComboBox
      :model-value="modelValue"
      :options="options"
      :label="inlineClear ? '' : label"
      :aria-label="inlineClear ? label : undefined"
      :placeholder="placeholder"
      :search-placeholder="placeholder"
      show-search
      use-api-results
      allow-deselect
      @update:model-value="emit('update:modelValue', $event)"
      @search="onSearch"
    >
      <template #footer="{ close }">
        <div :class="compactActionMenu ? '' : 'border-t border-n-weak p-2'">
          <button
            type="button"
            class="disabled:opacity-50 disabled:cursor-not-allowed"
            :class="[
              compactActionMenu
                ? [CHAT_ACTION_MENU_ROW_CLASS, CHAT_ACTION_MENU_NEUTRAL_CLASS]
                : 'w-full rounded-md px-3 py-2 text-start text-sm text-n-brand hover:bg-n-alpha-2',
            ]"
            :disabled="!query.trim() || hasExactMatch"
            @click="
              createCategory();
              close();
            "
          >
            {{ `${createLabel} «${query.trim()}»` }}
          </button>
        </div>
      </template>
    </ComboBox>
    <button
      v-if="modelValue && !inlineClear"
      type="button"
      class="self-start text-xs text-n-slate-10 underline"
      @click="emit('update:modelValue', '')"
    >
      {{ clearLabel }}
    </button>
  </div>
</template>
