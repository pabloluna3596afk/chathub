<script setup>
import { ref } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { nextValue, selectedLabels } from './filterState';

defineProps({
  filters: { type: Array, required: true },
  resultLabel: { type: String, required: true },
});
const emit = defineEmits(['change', 'clear', 'close']);
const expanded = ref('');
const openAt = key => {
  expanded.value = key;
};
defineExpose({ openAt });
</script>

<template>
  <div class="flex min-h-0 flex-col p-3.5">
    <div class="mb-3.5 flex shrink-0 items-center justify-between gap-3">
      <h2 class="m-0 text-sm font-medium text-n-slate-12">
        {{ $t('LIST_TOOLBAR.FILTERS') }}
      </h2>
      <Button
        intent="tertiary"
        size="xs"
        :label="$t('LIST_TOOLBAR.CLEAR')"
        @click="emit('clear')"
      />
    </div>
    <div
      v-overlay-scrollbar
      class="min-h-0 overflow-y-auto overscroll-contain"
      data-filter-sections
    >
      <section
        v-for="filter in filters"
        :key="filter.key"
        class="border-0 border-b border-solid border-n-weak"
      >
        <button
          type="button"
          class="flex min-h-10 w-full items-center gap-3 py-2 text-start text-ctl text-n-slate-12"
          :aria-expanded="expanded === filter.key"
          :aria-controls="`responsive-filter-${filter.key}`"
          :data-testid="`filter-section-${filter.key}`"
          @click="expanded = expanded === filter.key ? '' : filter.key"
        >
          <span class="shrink-0 font-medium">{{ filter.label }}</span>
          <span class="ms-auto min-w-0 truncate text-end text-n-slate-11">{{
            selectedLabels(filter).join(', ') || $t('LIST_TOOLBAR.ALL')
          }}</span>
          <span
            aria-hidden="true"
            class="size-3 shrink-0"
            :class="
              expanded === filter.key
                ? 'i-lucide-chevron-up'
                : 'i-lucide-chevron-down'
            "
          />
        </button>
        <div
          v-if="expanded === filter.key"
          :id="`responsive-filter-${filter.key}`"
          class="flex flex-col gap-1 pb-3"
        >
          <button
            v-for="option in filter.options"
            :key="option.value"
            type="button"
            class="flex min-h-8 items-start gap-2 rounded-md px-1 py-1.5 text-start text-ctl text-n-slate-12 hover:bg-n-alpha-2"
            :role="filter.multiple ? 'checkbox' : 'radio'"
            :aria-checked="[filter.value].flat().includes(option.value)"
            :data-testid="`filter-option-${filter.key}`"
            @click="emit('change', filter.key, nextValue(filter, option.value))"
          >
            <Checkbox
              v-if="filter.multiple"
              inert
              aria-hidden="true"
              tabindex="-1"
              class="shrink-0"
              :model-value="[filter.value].flat().includes(option.value)"
            />
            <span
              v-else
              class="size-4 shrink-0"
              :class="
                [filter.value].flat().includes(option.value)
                  ? 'i-lucide-check text-n-brand'
                  : ''
              "
            />
            <span class="min-w-0 break-words">{{ option.label }}</span>
          </button>
        </div>
      </section>
    </div>
    <Button
      intent="primary"
      size="sm"
      class="mt-3.5 w-full shrink-0"
      :label="resultLabel"
      @click="emit('close')"
    />
  </div>
</template>
