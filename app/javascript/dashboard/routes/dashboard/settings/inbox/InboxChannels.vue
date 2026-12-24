<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import OverlayScrollArea from 'dashboard/components-next/OverlayScrollArea.vue';
import StepProgress from 'dashboard/components/ui/StepProgress.vue';

const { t } = useI18n();
const route = useRoute();

const createFlowSteps = computed(() => {
  const steps = ['CHANNEL', 'INBOX', 'AGENT', 'FINISH'];

  const routes = {
    CHANNEL: 'settings_inbox_new',
    INBOX: 'settings_inboxes_page_channel',
    AGENT: 'settings_inboxes_add_agents',
    FINISH: 'settings_inbox_finish',
  };

  return steps.map(step => {
    return {
      title: t(`INBOX_MGMT.CREATE_FLOW.${step}.TITLE`),
      route: routes[step],
    };
  });
});

const currentStep = computed(() =>
  Math.max(
    createFlowSteps.value.findIndex(step => step.route === route.name) + 1,
    1
  )
);
</script>

<template>
  <!-- The padding goes inside the scroll area so it does not clip the card borders. -->
  <OverlayScrollArea
    class="mx-auto w-full max-w-7xl flex-1"
    content-class="px-6 max-md:px-4"
  >
    <div class="w-full max-w-3xl pb-10">
      <div class="mb-6">
        <StepProgress
          :steps="createFlowSteps.map(step => step.title)"
          :current="currentStep"
          :aria-label="t('INBOX_MGMT.CREATE_FLOW.PROGRESS')"
        />
      </div>
      <!-- Every step brings its own padding and scroll; here the page has one of each. -->
      <router-view
        class="[&]:!h-auto [&]:!max-w-full [&]:!overflow-visible [&]:!p-0"
      />
    </div>
  </OverlayScrollArea>
</template>
