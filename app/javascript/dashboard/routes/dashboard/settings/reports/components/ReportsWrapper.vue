<script setup>
import { computed } from 'vue';
import { useRoute } from 'vue-router';
import { useCopilotLauncher } from 'dashboard/composables/useCopilotLauncher';

const route = useRoute();
const { isLauncherVisible } = useCopilotLauncher();
const isPanel = computed(() => String(route.name).startsWith('report_panels_'));
const contentClass = computed(() => {
  if (isPanel.value) return 'min-h-full';
  return isLauncherVisible.value
    ? 'pb-[calc(env(safe-area-inset-bottom)+5rem)]'
    : 'pb-12';
});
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
    <div class="w-full" :class="contentClass">
      <router-view />
    </div>
  </div>
</template>
