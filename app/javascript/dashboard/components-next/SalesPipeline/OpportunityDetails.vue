<script setup>
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { getUserRole } from 'dashboard/helper/permissionsHelper';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { amountFromField, amountToField } from 'dashboard/helper/saleAmount';
import { salesErrorText } from 'dashboard/helper/salesError';
import { formatCurrencyAmount } from 'dashboard/constants/billing';
import StageStepper from './StageStepper.vue';
import OpportunityHistory from './OpportunityHistory.vue';
import LostReasonDialog from './LostReasonDialog.vue';
import WonDialog from './WonDialog.vue';

const props = defineProps({
  accountId: { type: [Number, String], required: true },
  conversationPanel: { type: Boolean, default: false },
  opportunityId: { type: Number, required: true },
});
const emit = defineEmits([
  'transitioned',
  'openContact',
  'deleteStarted',
  'deleteFinished',
]);
const store = useStore();
const currentUser = computed(() => store.getters.getCurrentUser);
const isAdmin = computed(
  () => getUserRole(currentUser.value, props.accountId) === 'administrator'
);
const { formatEventWhen } = useCalendarTime();
const { locale, t } = useI18n();
const opportunity = computed(() =>
  store.getters['opportunities/getById'](props.opportunityId)
);
const ui = computed(() => store.getters['opportunities/getUIFlags']);
const stages = computed(() => store.getters['opportunities/getStages']);
const reasons = computed(() =>
  store.getters['opportunities/getLostReasons']
    .filter(item => !item.archived)
    .map(item => ({ value: item.id, label: item.name }))
);
const inboxId = computed(() => opportunity.value?.inboxId);
// Like a conversation: only people with access to the inbox can own its sale.
const assignableAgents = computed(() =>
  inboxId.value
    ? store.getters['inboxAssignableAgents/getAssignableAgents']?.(
        inboxId.value
      )
    : store.getters['agents/getAgents']
);
watch(
  inboxId,
  id => {
    if (id)
      store.dispatch('inboxAssignableAgents/fetch', [id])?.catch(() => {});
  },
  { immediate: true }
);
const agents = computed(() =>
  (assignableAgents.value || []).map(agent => ({
    value: agent.id,
    label: agent.name,
    thumbnail: agent.thumbnail,
  }))
);
const menuOpen = ref(false);
const amountEditing = ref(false);
const amountInput = ref(null);
const saved = ref(false);
let savedTimer;
onBeforeUnmount(() => clearTimeout(savedTimer));
const flashSaved = () => {
  saved.value = true;
  clearTimeout(savedTimer);
  savedTimer = setTimeout(() => {
    saved.value = false;
  }, 1300);
};
const nextStage = computed(() => {
  const open = stages.value.filter(stage => stage.kind !== 'lost');
  return open[
    open.findIndex(stage => stage.id === opportunity.value?.stage.id) + 1
  ];
});
const amount = ref('');
const formattedAmount = computed(() =>
  formatCurrencyAmount(
    Number(amountFromField(amount.value)),
    opportunity.value?.currency || 'USD'
  )
);
const moreItems = computed(() => [
  {
    label: t('SALES_PIPELINE.OPEN_CONTACT'),
    action: 'contact',
    icon: 'i-lucide-user-round',
  },
]);
const assigneeId = ref(null);
const leaveGuard = ref(null);
const amountDirty = computed(
  () => amount.value !== amountToField(opportunity.value?.amount)
);
const assigneeDirty = computed(
  () => assigneeId.value !== (opportunity.value?.assignee?.id ?? '')
);
const fieldsDirty = computed(() => amountDirty.value || assigneeDirty.value);
const draftAssignee = computed(
  () =>
    agents.value.find(agent => agent.value === assigneeId.value) ||
    (opportunity.value.assignee?.id === assigneeId.value
      ? {
          label: opportunity.value.assignee.name,
          thumbnail: opportunity.value.assignee.thumbnail,
        }
      : null)
);
const discardFields = () => {
  amount.value = amountToField(opportunity.value.amount);
  assigneeId.value = opportunity.value.assignee?.id ?? '';
  amountEditing.value = false;
};
const pendingAction = ref(null);
let afterPendingAction;
const closePendingAction = async () => {
  const restoreFocus = afterPendingAction;
  afterPendingAction = undefined;
  pendingAction.value = null;
  await nextTick();
  restoreFocus?.();
};
const isDeleting = ref(false);
const error = ref('');
const busy = computed(
  () => store.getters['opportunities/getUIFlags'].isMutating
);
const moreSections = computed(() => [
  ...(!props.conversationPanel ? [{ items: moreItems.value }] : []),
  ...(isAdmin.value
    ? [
        {
          items: [
            {
              label: t('SALES_PIPELINE.DELETE'),
              action: 'delete',
              icon: 'i-lucide-trash-2',
              disabled: busy.value,
            },
          ],
        },
      ]
    : []),
]);
watch(
  opportunity,
  (value, previous) => {
    if (!value) return;
    if (!previous || amount.value === amountToField(previous.amount)) {
      amount.value = amountToField(value.amount);
    }
    if (!previous || assigneeId.value === (previous.assignee?.id ?? '')) {
      assigneeId.value = value.assignee?.id ?? '';
    }
  },
  { immediate: true }
);
const run = async promise => {
  const id = props.opportunityId;
  error.value = '';
  try {
    return await promise;
  } catch (e) {
    if (id === props.opportunityId) error.value = salesErrorText(e, t);
    return null;
  }
};
const saveFields = async () => {
  const value = amountFromField(amount.value);
  if (value === undefined) {
    error.value = t('SALES_PIPELINE.AMOUNT_INVALID');
    return;
  }
  const result = await run(
    store.dispatch('opportunities/update', {
      accountId: props.accountId,
      id: props.opportunityId,
      payload: {
        ...(amountDirty.value ? { amount: value } : {}),
        ...(assigneeDirty.value
          ? {
              assignee_id:
                assigneeId.value === '' ? null : Number(assigneeId.value),
            }
          : {}),
      },
    })
  );
  if (result) {
    discardFields();
    flashSaved();
  }
};
const editAmount = async () => {
  amountEditing.value = true;
  await nextTick();
  amountInput.value?.focus();
  amountInput.value?.select();
};
const saveAmount = async () => {
  if (!amountEditing.value) return;
  const value = amountFromField(amount.value);
  amountInput.value.setCustomValidity(
    value === undefined ? t('SALES_PIPELINE.AMOUNT_INVALID') : ''
  );
  if (value === undefined) {
    amountInput.value.reportValidity();
    return;
  }
  amountEditing.value = false;
  amount.value = amountToField(value);
};
watch(
  () => props.opportunityId,
  () => {
    discardFields();
    menuOpen.value = false;
    pendingAction.value = null;
    afterPendingAction = undefined;
    isDeleting.value = false;
    error.value = '';
    saved.value = false;
  }
);
const move = pipelineStageId =>
  run(
    store.dispatch('opportunities/transition', {
      accountId: props.accountId,
      id: props.opportunityId,
      action: 'move',
      payload: { pipeline_stage_id: pipelineStageId, reason: 'manual' },
    })
  );
const confirmPendingAction = async (payload = {}) => {
  const result = await run(
    store.dispatch('opportunities/transition', {
      accountId: props.accountId,
      id: props.opportunityId,
      action: pendingAction.value,
      payload,
      ...(afterPendingAction ? { waitForRefresh: true } : {}),
    })
  );
  if (result) {
    await closePendingAction();
    emit('transitioned', result);
  }
};
const deleteOpportunity = async () => {
  error.value = '';
  emit('deleteStarted', props.opportunityId);
  try {
    const removed = await store.dispatch('opportunities/remove', {
      accountId: props.accountId,
      id: props.opportunityId,
    });
    if (removed) isDeleting.value = false;
  } catch (e) {
    error.value = salesErrorText(e, t);
  } finally {
    emit('deleteFinished', props.opportunityId);
  }
};
const dateLabel = value =>
  formatEventWhen(new Date(value).toISOString(), locale.value);
const requestPendingAction = (action, afterClose) => {
  if (action === 'delete' && isAdmin.value) {
    error.value = '';
    isDeleting.value = true;
    return;
  }
  if (['win', 'lose', 'reopen'].includes(action)) {
    error.value = '';
    afterPendingAction = afterClose;
    pendingAction.value = action;
  }
};
defineExpose({
  requestPendingAction,
  requestLeave: () =>
    busy.value ? Promise.resolve(false) : leaveGuard.value.requestLeave(),
});
</script>

<template>
  <section
    v-if="opportunity"
    class="flex flex-col gap-3 text-[0.8125rem] leading-[1.125rem] text-n-slate-12"
  >
    <div :class="conversationPanel ? 'flex items-center gap-2' : 'contents'">
      <p
        v-if="conversationPanel && !opportunity.stale"
        class="m-0 flex-1 text-xs text-n-slate-11"
      >
        {{ $t('SALES_PIPELINE.PANEL.IN_STAGE') }}
        {{
          opportunity.daysInStage === 0
            ? $t('SALES_PIPELINE.PANEL.TODAY')
            : $t('SALES_PIPELINE.PANEL.DAYS', {
                count: opportunity.daysInStage,
              })
        }}
      </p>
      <MenuPopover
        v-if="isAdmin || !conversationPanel"
        v-model:open="menuOpen"
        :class="!conversationPanel ? '!absolute !end-12 !top-3' : ''"
        chat-menu
        show-section-dividers
        :label="$t('SALES_PIPELINE.MORE_OPTIONS')"
        :menu-sections="moreSections"
        @action="
          $event.action === 'delete'
            ? (isDeleting = true)
            : emit('openContact', opportunity)
        "
      >
        <template #trigger="{ toggle }">
          <Button
            v-tooltip.bottom="{
              content: $t('SALES_PIPELINE.MORE_OPTIONS'),
              popperClass: CHAT_ACTION_TOOLTIP_CLASS,
            }"
            intent="tertiary"
            icon="i-lucide-ellipsis"
            :aria-label="$t('SALES_PIPELINE.MORE_OPTIONS')"
            aria-haspopup="menu"
            :aria-expanded="menuOpen"
            @click="toggle"
          />
        </template>
      </MenuPopover>
    </div>
    <div v-if="fieldsDirty" class="flex items-center justify-end gap-2">
      <Button
        intent="secondary"
        :label="$t('SALES_PIPELINE.DISCARD')"
        :disabled="busy"
        @click="discardFields"
      />
      <Button
        intent="primary"
        :label="$t('SALES_PIPELINE.SETTINGS.SAVE')"
        :disabled="busy"
        :is-loading="busy"
        @click="saveFields"
      />
    </div>
    <UnsavedChangesGuard ref="leaveGuard" :has-unsaved-changes="fieldsDirty" />
    <div class="flex items-center gap-2">
      <input
        v-if="amountEditing"
        ref="amountInput"
        v-model="amount"
        data-amount-input
        type="text"
        inputmode="decimal"
        autocomplete="off"
        :aria-label="$t('SALES_PIPELINE.AMOUNT')"
        :disabled="busy"
        class="w-40 rounded-md border-0 bg-n-alpha-1 px-2 !text-base font-semibold text-n-slate-12 focus:ring-2 focus:ring-n-blue-9"
        @input="amountInput.setCustomValidity('')"
        @blur="saveAmount"
        @keydown.enter.prevent="saveAmount"
        @keydown.esc.stop="
          amount = amountToField(opportunity.amount);
          amountEditing = false;
        "
      />
      <button
        v-else
        type="button"
        data-amount-display
        :aria-label="$t('SALES_PIPELINE.AMOUNT')"
        :disabled="busy"
        class="min-w-0 rounded-md !px-0 text-start hover:bg-n-alpha-1 focus-visible:ring-2 focus-visible:ring-n-blue-9"
        :class="
          amount === ''
            ? '!text-[0.8125rem] text-n-slate-11'
            : '!text-base font-semibold tabular-nums text-n-slate-12'
        "
        @click="editAmount"
      >
        {{ amount === '' ? $t('SALES_PIPELINE.ADD_AMOUNT') : formattedAmount }}
      </button>
      <span class="ms-auto text-xs text-n-slate-11">{{
        opportunity.currency
      }}</span>
      <span v-if="saved" role="status" class="text-xs text-n-teal-11">{{
        $t('SALES_PIPELINE.SAVED')
      }}</span>
    </div>
    <p v-if="opportunity.stale" class="text-n-amber-11">
      {{
        $t('SALES_PIPELINE.STALE', {
          days: opportunity.daysInStage,
          count: opportunity.daysInStage,
        })
      }}
    </p>
    <p v-if="opportunity.closedAt" class="text-xs text-n-slate-11">
      {{
        $t(
          opportunity.status === 'won'
            ? 'SALES_PIPELINE.PANEL.CLOSED_WON'
            : 'SALES_PIPELINE.PANEL.CLOSED_LOST',
          {
            date: dateLabel(opportunity.closedAt * 1000),
            reason: opportunity.lostReason?.name,
          }
        )
      }}
    </p>
    <p
      v-if="opportunity.lostNote"
      class="whitespace-pre-wrap break-words text-n-slate-12"
    >
      {{ opportunity.lostNote }}
    </p>
    <StageStepper
      v-if="opportunity.status === 'open'"
      :stages="stages"
      include-won
      :stage-id="opportunity.stage.id"
      :disabled="busy || fieldsDirty"
      @win="requestPendingAction('win')"
      @move="move"
    />
    <p class="m-0 text-[0.8125rem] text-n-slate-11">
      <span class="font-medium text-n-slate-12">{{
        opportunity.stage.name
      }}</span>
      <span v-if="opportunity.status === 'open' && nextStage">
        · {{ $t('SALES_PIPELINE.NEXT_STAGE', { stage: nextStage.name }) }}</span
      >
    </p>
    <p v-if="error" role="alert" class="text-n-ruby-11">{{ error }}</p>
    <div class="flex flex-wrap items-center gap-2">
      <template v-if="opportunity.status === 'open'">
        <Button
          intent="secondary"
          icon="i-lucide-check"
          class="[&>span.flex-shrink-0]:text-n-teal-11"
          :label="$t('SALES_PIPELINE.WIN')"
          :disabled="busy || fieldsDirty"
          @click="requestPendingAction('win')"
        />
        <Button
          intent="secondary"
          icon="i-lucide-x"
          :label="$t('SALES_PIPELINE.LOSE')"
          :disabled="busy || fieldsDirty"
          @click="requestPendingAction('lose')"
        />
      </template>
      <Button
        v-else
        intent="secondary"
        :label="$t('SALES_PIPELINE.REOPEN')"
        :disabled="busy || fieldsDirty"
        @click="requestPendingAction('reopen')"
      />
    </div>
    <div v-if="isAdmin && isDeleting" class="pt-3">
      <div class="flex flex-wrap items-center gap-2">
        <p>{{ $t('SALES_PIPELINE.DELETE_CONFIRM') }}</p>
        <Button
          intent="destructive"
          :label="$t('SALES_PIPELINE.CONFIRM_ACTION')"
          :disabled="busy || fieldsDirty"
          :is-loading="busy"
          @click="deleteOpportunity"
        />
        <Button
          intent="tertiary"
          :label="$t('DIALOG.BUTTONS.CANCEL')"
          :disabled="busy || fieldsDirty"
          @click="isDeleting = false"
        />
      </div>
    </div>
    <LostReasonDialog
      v-if="pendingAction === 'lose'"
      :reasons="reasons"
      :busy="busy"
      :error="error"
      @confirm="confirmPendingAction"
      @close="closePendingAction"
    />
    <WonDialog
      v-if="pendingAction === 'win'"
      :amount="amount"
      :busy="busy"
      :error="error"
      @confirm="confirmPendingAction"
      @close="closePendingAction"
    />
    <div
      v-if="pendingAction === 'reopen'"
      class="flex flex-col gap-2 rounded-lg border border-n-weak p-3"
    >
      <p>{{ $t('SALES_PIPELINE.CONFIRM.reopen') }}</p>
      <div class="flex gap-2">
        <Button
          intent="primary"
          :label="$t('SALES_PIPELINE.CONFIRM_ACTION')"
          :disabled="busy || fieldsDirty"
          :is-loading="busy"
          @click="confirmPendingAction({})"
        />
        <Button
          intent="tertiary"
          :label="$t('DIALOG.BUTTONS.CANCEL')"
          :disabled="busy || fieldsDirty"
          @click="pendingAction = null"
        />
      </div>
    </div>
    <div
      v-if="!conversationPanel && opportunity.conversationDisplayId"
      class="pt-3"
    >
      <div
        v-if="opportunity.lastMessage"
        class="mb-2 rounded-lg bg-n-alpha-1 px-3 py-2"
      >
        <p class="m-0 break-words">
          {{ opportunity.lastMessage.content }}
        </p>
      </div>
      <RouterLink
        class="inline-flex relative h-8 w-fit items-center justify-center gap-2 rounded-md px-3 no-underline text-[0.8125rem] text-n-slate-12 focus-visible:ring-2 focus-visible:ring-n-blue-9 [@media(hover:none)]:before:absolute [@media(hover:none)]:before:-inset-1 [@media(hover:none)]:before:content-['']"
        :class="CRM_RAISED_SURFACE"
        :to="{
          name: 'inbox_conversation',
          params: {
            accountId,
            conversation_id: opportunity.conversationDisplayId,
          },
        }"
      >
        <span class="i-lucide-messages-square size-[0.9375rem]" />{{
          $t('SALES_PIPELINE.OPEN_CHAT')
        }}
      </RouterLink>
    </div>
    <div class="flex flex-col gap-2 pt-3">
      <div class="flex items-center gap-2">
        <div class="flex w-28 shrink-0 items-center gap-2 text-n-slate-11">
          <Icon
            icon="i-lucide-user-round"
            class="size-[0.9375rem] shrink-0"
          /><span>{{ $t('SALES_PIPELINE.OWNER') }}</span>
        </div>
        <MenuPopover
          chat-menu
          :label="$t('SALES_PIPELINE.OWNER')"
          :menu-items="[
            {
              value: '',
              label: $t('SALES_PIPELINE.UNASSIGNED'),
              icon: 'i-lucide-user-round-x',
              isSelected: !assigneeId,
            },
            ...agents.map(agent => ({
              ...agent,
              isSelected: agent.value === assigneeId,
            })),
          ]"
          @action="assigneeId = $event.value"
        >
          <template #thumbnail="{ item }">
            <Avatar
              v-if="item.value !== ''"
              :name="item.label"
              :src="item.thumbnail"
              :size="16"
              aria-hidden="true"
              rounded-full
            />
          </template>
          <template #trigger="{ toggle, open }">
            <Button
              intent="tertiary"
              class="-ms-3"
              :aria-label="$t('SALES_PIPELINE.OWNER')"
              aria-haspopup="menu"
              :aria-expanded="open"
              :disabled="busy"
              @click="toggle"
            >
              <Avatar
                v-if="draftAssignee"
                :name="draftAssignee.label"
                :src="draftAssignee.thumbnail"
                :size="20"
                rounded-full
                hide-offline-status
              />
              <span class="truncate">{{
                draftAssignee?.label || $t('SALES_PIPELINE.UNASSIGNED')
              }}</span>
              <Icon icon="i-lucide-chevron-down" class="size-3 shrink-0" />
            </Button>
          </template>
        </MenuPopover>
      </div>
      <div class="flex items-center gap-2">
        <div class="flex w-28 shrink-0 items-center gap-2 text-n-slate-11">
          <Icon
            icon="i-lucide-megaphone"
            class="size-[0.9375rem] shrink-0"
          /><span>{{ $t('SALES_PIPELINE.SOURCE') }}</span>
        </div>
        {{ $t(`SALES_PIPELINE.SOURCES.${opportunity.source}`) }}
      </div>
      <div v-if="opportunity.inbox" class="flex items-center gap-2">
        <div class="flex w-28 shrink-0 items-center gap-2 text-n-slate-11">
          <Icon
            icon="i-lucide-inbox"
            class="size-[0.9375rem] shrink-0"
          /><span>{{ $t('SALES_PIPELINE.INBOX') }}</span>
        </div>
        {{ opportunity.inbox.name }}
      </div>
    </div>
    <OpportunityHistory
      v-if="!ui.isFetchingRecord && !ui.error"
      :key="opportunity.id"
      class="pt-3"
      :entries="opportunity.stageChanges || []"
      :source="opportunity.source"
    />
  </section>
</template>
