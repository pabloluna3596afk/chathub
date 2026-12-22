<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useStore } from 'dashboard/composables/store';
import PlanCatalog from 'next/plans/PlanCatalog.vue';
import PlanPricingView from 'next/plans/PlanPricingView.vue';
import Button from 'next/button/Button.vue';
import { usePlanCatalog } from 'dashboard/composables/usePlanCatalog';
import { useAlert } from 'dashboard/composables';
import Auth from 'dashboard/api/auth';

const props = defineProps({ busy: { type: Boolean, default: false } });
const emit = defineEmits(['continue']);
const { t } = useI18n();
const { currentAccount } = useAccount();
const store = useStore();
const { plans, status, retry } = usePlanCatalog();
const signingOut = ref(false);
const signOut = async () => {
  signingOut.value = true;
  try {
    await Auth.logout();
    window.location.assign('/app/login');
  } catch {
    useAlert(t('ONBOARDING_LAYOUT.SIGN_OUT_ERROR'));
  } finally {
    signingOut.value = false;
  }
};
const comparing = ref(false);
const currentPlanId = computed(
  () =>
    currentAccount.value?.limits?.plan?.id ??
    currentAccount.value?.limits?.plan?.slug ??
    null
);
onMounted(() => {
  if (!currentAccount.value?.limits) store.dispatch('accounts/limits');
});
</script>

<template>
  <section
    class="mx-auto w-full max-w-lg space-y-6"
    data-testid="onboarding-plan"
  >
    <div
      v-if="status === 'loaded' && !plans.length"
      class="space-y-4"
      role="status"
    >
      <p class="text-sm text-n-slate-12">
        {{ t('ONBOARDING_LAYOUT.PLAN_UNAVAILABLE') }}
      </p>
      <Button
        intent="primary"
        :label="t('PLAN_CATALOG.RETRY')"
        @click="retry"
      />
      <Button
        intent="secondary"
        :label="t('ONBOARDING_LAYOUT.SIGN_OUT')"
        :is-loading="signingOut"
        @click="signOut"
      />
    </div>
    <PlanCatalog
      v-else
      context="onboarding"
      :current-plan-id="currentPlanId"
      :selected-plan-id="currentPlanId"
      can-select
      simple
    >
      <template #actions="{ currentPlan }">
        <p v-if="currentPlan" class="m-0 text-sm leading-6 text-n-slate-11">
          {{ t('PLAN_CATALOG.SUPPORT') }}
        </p>
        <Button
          v-if="currentPlan"
          :disabled="props.busy || currentPlan.state !== 'available'"
          :is-loading="props.busy"
          class="!min-h-12 w-full !bg-n-blue-11 !text-n-solid-1"
          :label="t('PLAN_CATALOG.CONTINUE', { plan: currentPlan.name })"
          data-testid="finish"
          @click="emit('continue')"
        />
        <Button
          :label="t('PLAN_CATALOG.COMPARE')"
          variant="outline"
          color="slate"
          class="!min-h-12 w-full"
          @click="comparing = true"
        />
      </template>
    </PlanCatalog>
    <PlanPricingView
      v-if="comparing"
      context="onboarding"
      :current-plan-id="currentPlanId"
      :selected-plan-id="currentPlanId"
      can-select
      @close="comparing = false"
    />
  </section>
</template>
