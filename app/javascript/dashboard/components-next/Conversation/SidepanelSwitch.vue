<script setup>
import { computed, watch } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CopilotNudge from 'dashboard/components-next/copilot/CopilotNudge.vue';
import {
  useCopilotDot,
  COPILOT_OPEN_SOURCES,
} from 'dashboard/composables/useCopilotDot';
import ButtonGroup from 'dashboard/components-next/buttonGroup/ButtonGroup.vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useCopilotEntryPoints } from 'dashboard/composables/useCopilotEntryPoints';

const { updateUISettings } = useUISettings();

const { uiSettings } = useUISettings();
const isContactSidebarOpen = computed(
  () => uiSettings.value.is_contact_sidebar_open
);
const isCopilotPanelOpen = computed(
  () => uiSettings.value.is_copilot_panel_open
);
const { showSidepanelCopilotTab } = useCopilotEntryPoints();

const handleContactSidebarToggle = () => {
  updateUISettings({
    is_contact_sidebar_open: !isContactSidebarOpen.value,
    is_copilot_panel_open: false,
  });
};

const { showDot, trackDotShown, openCopilot } = useCopilotDot();
watch(
  () =>
    showSidepanelCopilotTab.value &&
    !isContactSidebarOpen.value &&
    showDot.value,
  visible => {
    if (visible) trackDotShown(COPILOT_OPEN_SOURCES.SIDEBAR_TAB);
  },
  { immediate: true }
);
const handleCopilotSidebarToggle = () => {
  if (!isCopilotPanelOpen.value) {
    openCopilot(COPILOT_OPEN_SOURCES.SIDEBAR_TAB);
    return;
  }
  updateUISettings({
    is_contact_sidebar_open: false,
    is_copilot_panel_open: false,
  });
};

const keyboardEvents = {
  'Alt+KeyO': {
    action: handleContactSidebarToggle,
  },
};
useKeyboardEvents(keyboardEvents);
</script>

<template>
  <ButtonGroup
    :class="{ 'max-xl:invisible': isContactSidebarOpen }"
    class="flex flex-col justify-center items-center absolute top-24 ltr:right-2 rtl:left-2 bg-n-solid-2/90 backdrop-blur-lg border border-n-weak/50 rounded-full gap-1.5 p-1.5 shadow-sm transition-shadow duration-200 hover:shadow !z-50 max-md:gap-1 max-md:p-1 max-md:[&_button]:!size-8 max-md:[&_button]:!min-h-0 max-md:[&_button]:!min-w-0"
  >
    <Button
      v-tooltip.bottom="$t('CONVERSATION.SIDEBAR.CONTACT')"
      ghost
      slate
      sm
      :aria-pressed="isContactSidebarOpen"
      class="!rounded-full transition-all duration-[250ms] ease-out active:!scale-95 active:duration-75"
      :class="{
        'bg-n-alpha-2 !text-n-iris-9 active:!brightness-105 active:shadow-sm':
          isContactSidebarOpen,
      }"
      :aria-label="$t('CONVERSATION.SIDEBAR.CONTACT')"
      icon="i-lucide-user-round"
      @click="handleContactSidebarToggle"
    />
    <CopilotNudge v-if="showSidepanelCopilotTab" :show="showDot">
      <Button
        id="copilot-sidepanel-button"
        v-tooltip.bottom="$t('CONVERSATION.SIDEBAR.COPILOT')"
        ghost
        slate
        sm
        :aria-label="$t('CONVERSATION.SIDEBAR.COPILOT')"
        :aria-pressed="isCopilotPanelOpen"
        class="!rounded-full transition-all duration-[250ms] ease-out active:!scale-95 active:duration-75"
        :class="{
          'bg-n-alpha-2 !text-n-iris-9 active:!brightness-105 active:shadow-sm':
            isCopilotPanelOpen,
        }"
        icon="i-woot-copilot"
        @click="handleCopilotSidebarToggle"
      />
    </CopilotNudge>
  </ButtonGroup>
</template>
