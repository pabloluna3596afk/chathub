<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import StepProgress from 'dashboard/components/ui/StepProgress.vue';

const { t } = useI18n();
const route = useRoute();

// Route name => step name, in order.
const steps = computed(() => ({
  settings_teams_edit: t('TEAMS_SETTINGS.EDIT_FLOW.EDIT_WIZARD_DETAILS.TITLE'),
  settings_teams_edit_members: t(
    'TEAMS_SETTINGS.EDIT_FLOW.EDIT_WIZARD_AGENTS.TITLE'
  ),
  settings_teams_edit_finish: t(
    'TEAMS_SETTINGS.EDIT_FLOW.EDIT_WIZARD_FINISH.TITLE'
  ),
}));
const currentStep = computed(() =>
  Math.max(Object.keys(steps.value).indexOf(route.name) + 1, 1)
);
</script>

<template>
  <OverlayScrollArea class="mx-auto w-full max-w-7xl flex-1 !px-6 max-md:!px-4">
    <div class="w-full max-w-3xl pb-10">
      <div class="mb-6">
        <StepProgress
          :steps="Object.values(steps)"
          :current="currentStep"
          :aria-label="t('TEAMS_SETTINGS.EDIT_FLOW.CREATE.TITLE')"
        />
      </div>
      <router-view />
    </div>
  </OverlayScrollArea>
</template>
