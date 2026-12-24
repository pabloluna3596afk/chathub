import { computed } from 'vue';
import { useRoute } from 'vue-router';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useCopilotEntryPoints } from 'dashboard/composables/useCopilotEntryPoints';
import { useCopilotAskBar } from 'dashboard/composables/useCopilotAskBar';

// The floating Copilot button, and the room that scrolling pages leave under it.
export function useCopilotLauncher() {
  const route = useRoute();
  const { uiSettings } = useUISettings();
  const { showCopilotLauncher } = useCopilotEntryPoints();
  const { showAskBar } = useCopilotAskBar();

  const isLauncherVisible = computed(
    () =>
      showCopilotLauncher.value &&
      !showAskBar.value &&
      !uiSettings.value.is_copilot_panel_open &&
      route.name !== 'copilot_index'
  );
  return { isLauncherVisible };
}
