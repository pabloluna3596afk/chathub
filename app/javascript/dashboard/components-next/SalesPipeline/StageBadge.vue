<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';

const props = defineProps({ stage: { type: Object, required: true } });
const stages = useMapGetter('opportunities/getStages');
const colorClasses = {
  slate: 'bg-n-slate-3 text-n-slate-12',
  blue: 'bg-n-blue-3 text-n-blue-12',
  iris: 'bg-n-iris-3 text-n-iris-12',
  amber: 'bg-n-amber-3 text-n-amber-12',
  teal: 'bg-n-teal-3 text-n-teal-12',
  ruby: 'bg-n-ruby-3 text-n-ruby-12',
};
const colorClass = computed(
  () => colorClasses[props.stage.color] || colorClasses.slate
);
</script>

<template>
  <span
    class="inline-block min-w-0 max-w-full break-words whitespace-normal rounded px-2 py-0.5 text-xs font-medium"
    :class="colorClass"
  >
    {{ stage.name || stages.find(item => item.id === stage.id)?.name }}
  </span>
</template>
