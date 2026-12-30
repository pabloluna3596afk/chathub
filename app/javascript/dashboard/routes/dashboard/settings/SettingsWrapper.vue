<script setup>
import { computed } from 'vue';
import { useRoute } from 'vue-router';
import { useCopilotLauncher } from 'dashboard/composables/useCopilotLauncher';

defineProps({
  keepAlive: {
    type: Boolean,
    default: true,
  },
});

const route = useRoute();
const { isLauncherVisible } = useCopilotLauncher();

// Routes that manage filters/pagination via query params opt out of
// query-keyed remounts, else every filter change rebuilds the page.
const routeKey = computed(() =>
  route.meta.reuseOnQueryChange ? route.path : route.fullPath
);
</script>

<template>
  <div
    v-overlay-scrollbar
    class="flex flex-col w-full h-full m-0 pt-4 px-6 overflow-auto bg-n-surface-1"
    :class="[
      isLauncherVisible
        ? 'pb-[calc(env(safe-area-inset-bottom)+5rem)]'
        : 'pb-8',
      route.name === 'settings_integrations_shopify' &&
        'max-md:!h-[calc(100%-5rem)] max-md:!pb-8',
    ]"
  >
    <div class="flex items-start w-full max-w-5xl mx-auto">
      <router-view v-slot="{ Component }">
        <keep-alive v-if="keepAlive">
          <component :is="Component" :key="routeKey" />
        </keep-alive>
        <component :is="Component" v-else :key="routeKey" />
      </router-view>
    </div>
  </div>
</template>
