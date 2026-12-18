<script setup>
import { toRef } from 'vue';
import { useActivityTime } from 'dashboard/composables/useActivityTime';

const props = defineProps({
  createdAt: { type: Number, required: true },
});

const { isoTime, exactTime, relativeTime } = useActivityTime(
  toRef(props, 'createdAt')
);
</script>

<template>
  <time
    :datetime="isoTime"
    :title="exactTime"
    class="text-xs shrink-0 text-n-slate-10"
  >
    {{ relativeTime }}
  </time>
</template>
