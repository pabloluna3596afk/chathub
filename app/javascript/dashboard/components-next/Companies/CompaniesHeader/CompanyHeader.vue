<script setup>
import CompanyMoreActions from './components/CompanyMoreActions.vue';

defineProps({
  headerTitle: { type: String, required: true },
});

const emit = defineEmits(['create']);
</script>

<template>
  <header class="sticky top-0 z-10 px-6">
    <div
      class="flex flex-col sm:flex-row sm:items-center justify-between w-full py-3 sm:py-6 gap-3 sm:gap-2 mx-auto max-w-5xl"
    >
      <span class="text-xl font-medium truncate text-n-slate-12">
        {{ headerTitle }}
      </span>
      <div class="flex items-center flex-shrink-0 gap-2 sm:gap-4">
        <div class="flex items-center flex-shrink-0 gap-2">
          <CompanyMoreActions @create="emit('create')" />
        </div>
      </div>
    </div>
  </header>
</template>
