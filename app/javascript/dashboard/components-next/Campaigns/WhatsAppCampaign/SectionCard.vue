<script setup>
import { ref } from 'vue';

defineProps({
  title: {
    type: String,
    required: true,
  },
});

const isExpanded = ref(true);
</script>

<template>
  <section
    class="flex flex-col w-full rounded-xl outline outline-1 -outline-offset-1 outline-n-weak"
  >
    <button
      type="button"
      class="flex items-center justify-between w-full gap-2 px-3.5 py-3.5"
      :aria-expanded="isExpanded"
      @click="isExpanded = !isExpanded"
    >
      <h2 class="text-heading-2 text-n-slate-12">{{ title }}</h2>
      <span
        class="transition-transform duration-200 size-4 text-n-slate-11 i-lucide-chevron-down"
        :class="{ 'rotate-180': isExpanded }"
      />
    </button>
    <template v-if="isExpanded">
      <div class="flex flex-col gap-3 px-3.5 pb-3.5">
        <slot />
      </div>
    </template>
  </section>
</template>
