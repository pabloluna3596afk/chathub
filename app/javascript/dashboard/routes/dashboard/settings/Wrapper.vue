<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useCopilotLauncher } from 'dashboard/composables/useCopilotLauncher';
import SettingsHeader from './SettingsHeader.vue';

const props = defineProps({
  headerTitle: { type: String, default: '' },
  icon: { type: String, default: '' },
  keepAlive: { type: Boolean, default: true },
  routeViewKey: { type: String, default: '' },
  showBackButton: { type: Boolean, default: false },
  backUrl: { type: [String, Object], default: '' },
  fullWidth: { type: Boolean, default: false },
});

const { t } = useI18n();
const { isLauncherVisible } = useCopilotLauncher();

const showSettingsHeader = computed(
  () => props.headerTitle || props.icon || props.showBackButton
);

const headerClass = computed(() =>
  props.fullWidth ? 'z-20 w-full' : 'z-20 max-w-7xl w-full mx-auto'
);

// Full width pages scroll on their own and read the clearance at the end of their scroll.
const launcherClearance = computed(() => {
  if (!isLauncherVisible.value) return '';
  return props.fullWidth
    ? '[--copilot-clearance:calc(env(safe-area-inset-bottom)_+_5rem)]'
    : 'pb-[calc(env(safe-area-inset-bottom)+4rem)]';
});

const viewClass = computed(() =>
  props.fullWidth
    ? 'flex-1 min-h-0 overflow-hidden px-0'
    : 'px-4 overflow-hidden'
);
</script>

<template>
  <div
    class="flex flex-col h-full m-0 bg-n-surface-1 w-full"
    :class="launcherClearance"
  >
    <SettingsHeader
      v-if="showSettingsHeader"
      :icon="icon"
      :header-title="t(headerTitle)"
      :show-back-button="showBackButton"
      :back-url="backUrl"
      :class="headerClass"
    />

    <router-view v-slot="{ Component }" :class="viewClass">
      <component
        :is="Component"
        v-if="!keepAlive"
        :key="routeViewKey || $route.fullPath"
      />
      <keep-alive v-else>
        <component :is="Component" :key="routeViewKey || $route.fullPath" />
      </keep-alive>
    </router-view>
  </div>
</template>
