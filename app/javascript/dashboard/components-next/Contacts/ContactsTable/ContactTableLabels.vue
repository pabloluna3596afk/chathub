<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';

import Label from 'dashboard/components-next/label/Label.vue';

const props = defineProps({
  labelTitles: {
    type: Array,
    default: () => [],
  },
});

// Two fit in a row of the table; the rest are named in the tooltip of the counter.
const MAX_VISIBLE = 2;
const EMPTY = '—';

const accountLabels = useMapGetter('labels/getLabels');

const resolvedLabels = computed(() => {
  const titles = props.labelTitles || [];
  if (!titles.length) return [];

  return titles.map(title => {
    const accountLabel = accountLabels.value?.find(
      label => label.title === title
    );
    return accountLabel || title;
  });
});

const visibleLabels = computed(() =>
  resolvedLabels.value.slice(0, MAX_VISIBLE)
);
const hiddenTitles = computed(() =>
  (props.labelTitles || []).slice(MAX_VISIBLE)
);
</script>

<template>
  <div
    v-if="resolvedLabels.length"
    class="flex items-center gap-1 min-w-0 max-w-full whitespace-nowrap"
  >
    <Label
      v-for="(label, index) in visibleLabels"
      :key="typeof label === 'string' ? `${label}-${index}` : label.id"
      :label="label"
      compact
      class="flex-shrink-0"
    />
    <span
      v-if="hiddenTitles.length"
      class="rounded bg-n-alpha-2 px-1.5 text-xs text-n-slate-11"
      :data-tip="hiddenTitles.join(', ')"
    >
      <span aria-hidden="true">{{ `+${hiddenTitles.length}` }}</span>
      <span class="sr-only">{{ hiddenTitles.join(', ') }}</span>
    </span>
  </div>
  <span v-else class="text-n-slate-10">{{ EMPTY }}</span>
</template>
