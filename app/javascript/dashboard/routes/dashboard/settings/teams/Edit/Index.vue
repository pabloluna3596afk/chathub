<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import StepProgress from 'dashboard/components/ui/StepProgress.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { providePageSave } from 'dashboard/composables/usePageSave';

const { t } = useI18n();
const route = useRoute();
const pageSave = providePageSave();
const allowNavigation = to =>
  ['settings_teams_edit', 'settings_teams_edit_members'].includes(to.name) &&
  to.params.teamId === route.params.teamId &&
  to.params.accountId === route.params.accountId;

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
      <router-view v-slot="{ Component }">
        <KeepAlive :key="`${route.params.accountId}:${route.params.teamId}`">
          <component :is="Component" :key="route.name" />
        </KeepAlive>
      </router-view>
      <SaveBar
        :has-changes="pageSave.hasChanges.value"
        :saving="pageSave.saving.value"
        :failed-sections="pageSave.error.value"
        :allow-navigation="allowNavigation"
        @save="pageSave.save"
        @discard="pageSave.discard"
      />
    </div>
  </OverlayScrollArea>
</template>
