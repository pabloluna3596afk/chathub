<script setup>
import { useCopilotLauncher } from 'dashboard/composables/useCopilotLauncher';

const { isLauncherVisible } = useCopilotLauncher();
</script>

<template>
  <div
    v-overlay-scrollbar
    class="overflow-auto bg-n-surface-1 w-full px-4 md:px-6 lg:px-8"
  >
    <div
      class="w-full"
      :class="
        isLauncherVisible
          ? 'pb-[calc(env(safe-area-inset-bottom)+5rem)]'
          : 'pb-12'
      "
    >
      <router-view />
    </div>
  </div>
</template>
