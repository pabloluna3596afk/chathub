<script setup>
import { onMounted, provide } from 'vue';
import { useRoute } from 'vue-router';

defineProps({
  keepAlive: { type: Boolean, default: true },
});
provide('compactActionMenu', true);
import { useStore } from 'dashboard/composables/store';

const store = useStore();
const currentRoute = useRoute();

onMounted(() => {
  if (currentRoute.name !== 'campaigns_whatsapp_index')
    store.dispatch('campaigns/get');
  store.dispatch('labels/get');
});
</script>

<template>
  <div
    v-overlay-scrollbar
    class="flex flex-col justify-between flex-1 h-full m-0 overflow-auto bg-n-surface-1"
  >
    <router-view v-slot="{ Component, route }">
      <keep-alive v-if="keepAlive">
        <component :is="Component" :key="route.name" />
      </keep-alive>
      <component :is="Component" v-else />
    </router-view>
  </div>
</template>
