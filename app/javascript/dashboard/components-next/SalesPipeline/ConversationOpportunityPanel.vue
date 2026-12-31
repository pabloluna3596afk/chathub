<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { salesErrorText } from 'dashboard/helper/salesError';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import StageStepper from './StageStepper.vue';
import { useSaleAmount } from 'dashboard/composables/useSaleAmount';
import OpportunityDetails from './OpportunityDetails.vue';

const props = defineProps({
  contactView: { type: Boolean, default: false },
  accountId: { type: [Number, String], required: true },
  contactId: { type: Number, required: true },
  conversationDisplayId: { type: [Number, String], default: null },
});
const store = useStore();
const detailsDialog = ref(null);
const { money } = useSaleAmount(() => props.accountId);
const stages = computed(() => store.getters['opportunities/getStages']);
const { t } = useI18n();
const opportunity = computed(() => {
  const record = store.getters['opportunities/getConversationOpportunity'];
  return store.state.opportunities.accountId === Number(props.accountId) &&
    record?.contact?.id === props.contactId
    ? record
    : null;
});
let contextVersion = 0;
onBeforeUnmount(() => {
  contextVersion += 1;
});
const ui = computed(() => store.getters['opportunities/getUIFlags']);
const canCreate = computed(() => store.getters['opportunities/isActivated']);
const pipelineReady = computed(
  () => store.getters['opportunities/isActivated']
);
const loadError = computed(
  () => ui.value.conversationError || (!pipelineReady.value && ui.value.error)
);
const createError = ref('');
const MILLISECONDS_PER_DAY = 24 * 60 * 60 * 1000;
const recentClosure = computed(
  () =>
    opportunity.value?.closedAt &&
    Date.now() - opportunity.value.closedAt * 1000 <
      store.getters['opportunities/getSettings'].reentryDays *
        MILLISECONDS_PER_DAY
);
const noCurrentSale = computed(
  () =>
    !opportunity.value ||
    (opportunity.value.status !== 'open' && !recentClosure.value)
);
const load = async (retryCatalog = false) => {
  const version = contextVersion;
  createError.value = '';
  try {
    if (props.contactView)
      await store.dispatch('opportunities/setAccount', props.accountId);
    if (retryCatalog && !pipelineReady.value) {
      await store.dispatch('opportunities/fetchPipeline', {
        accountId: props.accountId,
      });
    }
    if (version !== contextVersion || !pipelineReady.value) return;
    await Promise.all([
      store.dispatch('agents/get'),
      store.dispatch('opportunities/fetchContactOpportunity', {
        accountId: props.accountId,
        contactId: props.contactId,
      }),
    ]);
  } catch {
    // Shared store flags expose the API error and retry action.
  }
};
const create = async () => {
  const version = contextVersion;
  createError.value = '';
  try {
    await store.dispatch('opportunities/create', {
      accountId: props.accountId,
      payload: {
        contact_id: props.contactId,
        conversation_display_id: props.conversationDisplayId,
        assignee_id: null,
        amount: null,
      },
    });
    if (version !== contextVersion) return;
    await load();
  } catch (error) {
    if (version !== contextVersion) return;
    if (error.response?.data?.error === 'open_opportunity_exists') {
      await load();
      return;
    }
    createError.value = salesErrorText(error, t);
  }
};
onMounted(() => load(props.contactView));
watch(
  () => [props.accountId, props.contactId],
  () => {
    contextVersion += 1;
    load();
  },
  { flush: 'sync' }
);
</script>

<template>
  <div
    class="text-sm text-n-slate-11"
    :class="
      contactView
        ? 'flex flex-wrap items-center justify-between gap-x-3 gap-y-1'
        : 'flex flex-col gap-2'
    "
  >
    <div
      v-if="!opportunity && (ui.isFetchingRecord || ui.isFetchingPipeline)"
      role="status"
      :aria-label="$t('SALES_PIPELINE.LOADING')"
      class="flex flex-col gap-2 animate-pulse"
    >
      <div v-for="line in 3" :key="line" class="h-3 rounded bg-n-slate-3" />
    </div>
    <p v-else-if="loadError" role="alert">
      {{ $t('SALES_PIPELINE.PANEL.ERROR') }}
    </p>
    <p v-else-if="contactView && !pipelineReady">
      {{ $t('CONTACTS_LAYOUT.DETAILS.NO_PIPELINE') }}
    </p>
    <p v-else-if="noCurrentSale && pipelineReady && !ui.isFetchingRecord">
      {{ $t('SALES_PIPELINE.PANEL.NONE') }}
    </p>
    <p
      v-if="noCurrentSale && opportunity && !ui.isFetchingRecord"
      class="text-xs"
    >
      {{ $t('SALES_PIPELINE.PANEL.LAST_SALE') }}
    </p>
    <OpportunityDetails
      v-if="!contactView && pipelineReady && opportunity"
      :key="opportunity.id"
      :account-id="accountId"
      :opportunity-id="opportunity.id"
      conversation-panel
    />
    <template v-if="contactView && pipelineReady && opportunity">
      <div
        class="flex w-full min-w-0 flex-col gap-2 sm:flex-row sm:items-center sm:gap-4"
      >
        <button
          type="button"
          class="flex min-w-0 flex-1 items-start gap-2 text-start"
          @click="detailsDialog.open()"
        >
          <span
            class="i-lucide-trending-up mt-0.5 size-4 shrink-0 text-n-slate-11"
          />
          <span class="min-w-0">
            <span class="block break-words text-sm font-medium text-n-slate-12"
              >{{
                opportunity.title || $t('CONTACTS_LAYOUT.DETAILS.CURRENT_SALE')
              }}
              · {{ money(opportunity.amount, opportunity.currency) }}</span
            >
            <span
              v-if="opportunity.title"
              class="block text-xs text-n-slate-11"
              >{{ $t('CONTACTS_LAYOUT.DETAILS.CURRENT_SALE') }}</span
            >
          </span>
        </button>
        <div class="min-w-0 flex-1">
          <StageStepper
            :stages="stages"
            :stage-id="opportunity.stage.id"
            brand-progress
            disabled
          />
        </div>
        <span class="text-xs text-n-slate-12">{{
          opportunity.stage.name
        }}</span>
      </div>
      <Dialog
        ref="detailsDialog"
        :title="$t('CONTACTS_LAYOUT.DETAILS.CURRENT_SALE')"
        :show-confirm-button="false"
        :show-cancel-button="false"
        body-scroll
        width="lg"
      >
        <OpportunityDetails
          :account-id="accountId"
          :opportunity-id="opportunity.id"
          conversation-panel
        />
      </Dialog>
    </template>
    <template
      v-if="
        !ui.isFetchingRecord && !loadError && pipelineReady && noCurrentSale
      "
    >
      <Button
        v-if="canCreate"
        :intent="contactView ? 'link' : 'secondary'"
        :disabled="ui.isMutating"
        :is-loading="ui.isMutating"
        :label="$t('SALES_PIPELINE.CREATE')"
        @click="create"
      />
      <p v-if="createError" role="alert" class="text-n-ruby-11">
        {{ createError }}
      </p>
    </template>
    <Button
      v-if="loadError"
      intent="link"
      :label="$t('SALES_PIPELINE.RETRY')"
      @click="load(true)"
    />
  </div>
</template>
