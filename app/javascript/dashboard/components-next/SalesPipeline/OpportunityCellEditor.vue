<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import { amountFromField, amountToField } from 'dashboard/helper/saleAmount';
import StageDot from './StageDot.vue';

const props = defineProps({
  row: { type: Object, required: true },
  field: { type: String, required: true },
  label: { type: String, required: true },
  stages: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['save', 'action']);
const store = useStore();
const { t } = useI18n();
const open = ref(false);
const editing = ref(false);
const draft = ref('');
const input = ref(null);
const emptyAction = computed(() => {
  if (props.field === 'amount' && props.row.amount == null)
    return t('SALES_PIPELINE.ADD_AMOUNT');
  if (props.field === 'owner' && !props.row.assignee)
    return t('SALES_PIPELINE.ASSIGN');
  return '';
});
const emptyDescription = computed(() =>
  emptyAction.value
    ? `${t('GENERAL.TABLE.NO_DATA')}. ${emptyAction.value}`
    : undefined
);
const trigger = ref(null);
const agents = computed(() =>
  props.row.inboxId
    ? store.getters['inboxAssignableAgents/getAssignableAgents'](
        props.row.inboxId
      )
    : store.getters['agents/getAgents']
);
watch(open, value => {
  if (value && props.field === 'owner' && props.row.inboxId)
    store.dispatch('inboxAssignableAgents/fetch', [props.row.inboxId]);
});
const items = computed(() =>
  props.field === 'stage'
    ? props.stages.map(stage => ({
        value: stage.id,
        label: stage.name,
        stage,
        isSelected: stage.id === props.row.stage.id,
        disabled:
          props.disabled ||
          (props.row.status !== 'open' && stage.kind !== 'open'),
      }))
    : [
        {
          value: null,
          label: t('SALES_PIPELINE.UNASSIGNED'),
          icon: 'i-lucide-user-round-x',
        },
        ...(agents.value || []).map(agent => ({
          value: agent.id,
          label: agent.name,
          thumbnail: { name: agent.name, src: agent.thumbnail },
        })),
      ].map(item => ({
        ...item,
        isSelected: item.value === (props.row.assignee?.id ?? null),
        disabled: props.disabled,
      }))
);
const choose = item => {
  if (props.field === 'owner') {
    if (item.value !== (props.row.assignee?.id ?? null))
      emit('save', {
        opportunity: props.row,
        payload: { assignee_id: item.value },
        patch: {
          assignee: item.value
            ? agents.value.find(agent => agent.id === item.value)
            : null,
        },
      });
    return;
  }
  if (item.value === props.row.stage.id) return;
  if (item.stage.kind !== 'open') {
    emit('action', {
      opportunity: props.row,
      action: item.stage.kind === 'won' ? 'win' : 'lose',
    });
  } else {
    emit('save', {
      opportunity: props.row,
      action: props.row.status === 'open' ? 'move' : 'reopen',
      payload: { pipeline_stage_id: item.value, reason: 'manual' },
    });
  }
};
const startAmount = async () => {
  draft.value = amountToField(props.row.amount);
  editing.value = true;
  await nextTick();
  input.value?.focus({ preventScroll: true });
  input.value?.select();
};
const finishAmount = async (cancel = false, restoreFocus = false) => {
  if (!editing.value) return;
  const amount = amountFromField(draft.value);
  if (!cancel && amount === undefined) {
    input.value.setCustomValidity(t('SALES_PIPELINE.AMOUNT_INVALID'));
    input.value.reportValidity();
    input.value.focus({ preventScroll: true });
    return;
  }
  editing.value = false;
  if (!cancel && amountToField(amount) !== amountToField(props.row.amount))
    emit('save', { opportunity: props.row, payload: { amount } });
  if (restoreFocus) {
    await nextTick();
    trigger.value?.focus({ preventScroll: true });
  }
};
const cellClass =
  'group/cell flex h-8 w-full min-w-0 items-center gap-1.5 rounded-md px-1.5 text-start text-ctl hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand aria-disabled:cursor-wait';
</script>

<template>
  <div class="-mx-1.5 min-w-0" @click.stop @keydown.esc.stop>
    <template v-if="field === 'amount'">
      <input
        v-if="editing"
        ref="input"
        v-model="draft"
        inputmode="decimal"
        :aria-label="label"
        class="h-8 w-full min-w-0 rounded-md border border-n-weak bg-n-surface-1 px-1.5 text-end text-ctl tabular-nums text-n-slate-12 focus:outline focus:outline-1 focus:outline-n-brand"
        @input="input.setCustomValidity('')"
        @blur="finishAmount()"
        @keydown.enter.prevent.stop="finishAmount(false, true)"
        @keydown.esc.prevent.stop="finishAmount(true, true)"
      />
      <button
        v-else
        ref="trigger"
        type="button"
        :data-opportunity-cell="`${row.id}-${field}`"
        :aria-label="label"
        :aria-disabled="disabled"
        :aria-description="emptyDescription"
        class="justify-end tabular-nums"
        :class="[cellClass]"
        @click="!disabled && startAmount()"
      >
        <slot />
      </button>
    </template>
    <MenuPopover
      v-else
      v-model:open="open"
      chat-menu
      close-on-tab
      align="start"
      :label="label"
      :menu-items="items"
      @action="choose"
    >
      <template #trigger="{ toggle }">
        <button
          type="button"
          :data-opportunity-cell="`${row.id}-${field}`"
          :aria-label="label"
          aria-haspopup="menu"
          :aria-expanded="open"
          :aria-disabled="disabled"
          :aria-description="emptyDescription"
          :class="cellClass"
          @click="!disabled && toggle()"
        >
          <slot />
        </button>
      </template>
      <template v-if="field === 'stage'" #thumbnail="{ item }">
        <StageDot :color="item.stage.color" />
      </template>
      <template v-else #thumbnail="{ item }">
        <Avatar
          v-if="item.thumbnail"
          :name="item.thumbnail.name"
          :src="item.thumbnail.src"
          :size="16"
          rounded-full
          hide-offline-status
        />
      </template>
    </MenuPopover>
  </div>
</template>
