<script setup>
import { computed } from 'vue';
import { useRoute } from 'vue-router';

const route = useRoute();
const isPanel = computed(() => String(route.name).startsWith('report_panels_'));
</script>

<template>
  <div
    class="w-full overflow-auto"
    :class="
      isPanel
        ? 'h-full bg-crm-menu-light dark:bg-crm-menu-dark'
        : 'bg-n-surface-1 px-4 md:px-6 lg:px-8'
    "
  >
    <div class="w-full" :class="isPanel ? 'min-h-full' : 'pb-12'">
      <router-view />
    </div>
  </div>
</template>
