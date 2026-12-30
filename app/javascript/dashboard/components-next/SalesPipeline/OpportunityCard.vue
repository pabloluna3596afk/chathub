<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { fromUnixTime } from 'date-fns';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import {
  CHAT_ACTION_MENU_CLASS,
  CHAT_ACTION_MENU_SEPARATOR_CLASS,
} from 'dashboard/helper/chatActionMenu';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { useSaleAmount } from 'dashboard/composables/useSaleAmount';
import ContextMenu from 'dashboard/components/ui/ContextMenu.vue';
import MenuItem from 'dashboard/components-next/dropdown-menu/MenuItem.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import CardAvatar from 'dashboard/components-next/Conversation/ConversationCard/CardAvatar.vue';
import {
  opportunityMovementDays,
  DEFAULT_OPPORTUNITY_SORT,
} from 'dashboard/helper/opportunityOrder';
import StageDot from './StageDot.vue';
import SaleMessagePreview from './SaleMessagePreview.vue';

const props = defineProps({
  sortOrder: { type: String, default: DEFAULT_OPPORTUNITY_SORT },
  opportunity: { type: Object, required: true },
  stages: { type: Array, default: () => [] },
  inbox: { type: Object, default: null },
  selected: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  canDelete: { type: Boolean, default: false },
});
const emit = defineEmits(['open', 'navigate', 'action']);
const { t } = useI18n();
const { money } = useSaleAmount();
const menuPosition = ref(null);
const isOpen = computed(() => props.opportunity.stage.kind === 'open');
const moveStages = computed(() =>
  props.stages.filter(
    stage => stage.kind === 'open' && stage.id !== props.opportunity.stage.id
  )
);
const tooltip = content => ({
  content,
  placement: 'bottom',
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
});
const amount = computed(() =>
  money(props.opportunity.amount, props.opportunity.currency || 'USD')
);
const days = computed(
  () =>
    props.opportunity.daysInStage ??
    Math.max(
      0,
      Math.floor((Date.now() / 1000 - props.opportunity.stageEnteredAt) / 86400)
    )
);
const movementOrder = computed(() =>
  ['recent_movement', 'oldest_movement'].includes(props.sortOrder)
);
const displayedAt = computed(() =>
  movementOrder.value
    ? (props.opportunity.movementAt ?? props.opportunity.stageEnteredAt)
    : props.opportunity.stageEnteredAt
);
const age = computed(() => {
  if (props.sortOrder === 'oldest_movement' && !isOpen.value) return '';
  if (movementOrder.value) {
    const count = opportunityMovementDays(props.opportunity);
    return `${t('SALES_PIPELINE.NO_MOVEMENT')}: ${count ? t('SALES_PIPELINE.MOVEMENT_DAYS', count, { count }) : t('SALES_PIPELINE.CARD_AGE.TODAY')}`;
  }
  if (days.value === 0) return t('SALES_PIPELINE.CARD_AGE.TODAY');
  if (days.value === 1) return t('SALES_PIPELINE.CARD_AGE.YESTERDAY');
  return t('SALES_PIPELINE.CARD_AGE.DAYS', { count: days.value });
});
// Without a limit the stage is set to "No stale alert".
const stale = computed(() => {
  const limit = props.opportunity.stage.staleAfterDays;
  return isOpen.value && limit != null && days.value >= limit;
});
const chooseAction = (action, stageId) => {
  menuPosition.value = null;
  if (action === 'conversation') emit('navigate', props.opportunity);
  else emit('action', { action, stageId, opportunity: props.opportunity });
};
const openContextMenu = event => {
  // A long touch remains the drag gesture.
  if (event.pointerType === 'touch' || props.disabled) return;
  menuPosition.value = { x: event.clientX, y: event.clientY };
};
const openActions = event => {
  if (menuPosition.value) {
    menuPosition.value = null;
    return;
  }
  const rect = event.currentTarget.getBoundingClientRect();
  menuPosition.value = { x: rect.left, y: rect.bottom + 4 };
};
</script>

<template>
  <article
    class="group relative select-none flex flex-col rounded-lg px-2.5 py-[0.5625rem] text-[0.8125rem] leading-[1.125rem]"
    :class="[CRM_RAISED_SURFACE, selected ? '!bg-n-slate-4' : '']"
    @contextmenu.prevent="openContextMenu"
  >
    <button
      type="button"
      data-drag-trigger
      data-opportunity-open
      class="cursor-grab active:cursor-grabbing absolute inset-0 rounded-lg border-0 bg-transparent outline-none focus-visible:!outline focus-visible:!outline-2 focus-visible:!outline-n-blue-9"
      :aria-label="
        $t('SALES_PIPELINE.DETAILS_FOR', { name: opportunity.contact.name })
      "
      @click="emit('open', opportunity.id)"
      @keydown.shift.f10.prevent="openActions"
    />
    <div
      class="pointer-events-none relative m-0 flex items-center gap-2 min-w-0"
    >
      <CardAvatar
        :contact="opportunity.contact"
        class="pointer-events-auto -my-px"
        :badge-class="[
          '!size-3 !-bottom-1.5 !-end-1.5 !outline !outline-2 !outline-offset-0 [&_.channel-icon]:!size-3',
          selected
            ? '!bg-n-slate-4 !outline-n-slate-4'
            : '!bg-ctl-raised !outline-[color:rgb(var(--raised-color))]',
        ]"
        :inbox="inbox"
        :enable-selection="false"
      />
      <h3
        class="m-0 min-w-0 flex-1 truncate text-[0.8125rem] leading-[1.125rem] font-medium text-n-slate-12"
      >
        <button
          v-tooltip="tooltip(opportunity.contact.name)"
          type="button"
          data-card-contact
          data-drag-trigger
          class="pointer-events-auto block w-full cursor-pointer truncate rounded p-0 text-start font-medium hover:text-n-blue-11 focus-visible:ring-2 focus-visible:ring-n-brand"
          :aria-label="
            $t('SALES_PIPELINE.CONTACT_DETAILS_FOR', {
              name: opportunity.contact.name,
            })
          "
          @click="chooseAction('contact')"
        >
          {{ opportunity.contact.name }}
        </button>
      </h3>
      <span
        class="min-w-0 max-w-[55%] truncate tabular-nums"
        :class="
          opportunity.amount == null
            ? 'font-normal text-n-slate-11'
            : 'font-medium text-n-slate-12'
        "
        >{{ opportunity.amount != null ? amount : '' }}</span
      >
    </div>
    <SaleMessagePreview
      class="pointer-events-none relative my-[0.3125rem] text-n-slate-11"
      :message="opportunity.lastMessage"
    />
    <div
      class="pointer-events-none relative flex items-center gap-1 h-6 -mb-[0.1875rem] text-xs leading-4 text-n-slate-11"
    >
      <time
        :datetime="
          displayedAt ? fromUnixTime(displayedAt).toISOString() : undefined
        "
        class="shrink-0"
        :class="stale ? 'text-n-amber-12 dark:text-n-amber-11' : ''"
        >{{ age }}</time
      >
      <div class="ms-auto flex shrink-0 items-center gap-1.5">
        <div
          class="pointer-events-auto flex items-center opacity-0 group-hover:opacity-100 group-focus-within:opacity-100 [@media(hover:none)]:opacity-100"
          :class="{ '!opacity-100': menuPosition }"
        >
          <Button
            v-if="opportunity.conversationDisplayId"
            v-tooltip="tooltip($t('SALES_PIPELINE.OPEN_CHAT'))"
            data-card-chat
            intent="tertiary"
            size="xs"
            icon="i-lucide-message-circle"
            :aria-label="$t('SALES_PIPELINE.OPEN_CHAT')"
            :disabled="disabled"
            @click="emit('navigate', opportunity)"
          />
          <Button
            v-tooltip="tooltip($t('SALES_PIPELINE.MORE_ACTIONS'))"
            data-card-actions
            intent="tertiary"
            size="xs"
            icon="i-lucide-ellipsis"
            aria-haspopup="menu"
            :aria-expanded="!!menuPosition"
            :aria-label="
              $t('SALES_PIPELINE.CARD_ACTIONS', {
                name: opportunity.contact.name,
              })
            "
            :disabled="disabled"
            @click="openActions"
          />
        </div>
        <span
          v-if="opportunity.assignee"
          v-tooltip="tooltip(opportunity.assignee.name)"
          data-card-assignee
          class="pointer-events-auto inline-flex size-[1.125rem] shrink-0"
          :aria-label="opportunity.assignee.name"
          ><Avatar
            :name="opportunity.assignee.name"
            :src="opportunity.assignee.thumbnail"
            :size="18"
            rounded-full
        /></span>
      </div>
    </div>
    <ContextMenu
      v-if="menuPosition"
      :x="menuPosition.x"
      :y="menuPosition.y"
      @close="menuPosition = null"
    >
      <div :class="CHAT_ACTION_MENU_CLASS" data-sale-menu role="menu">
        <MenuItem
          v-if="opportunity.conversationDisplayId"
          chat-menu
          @click="chooseAction('conversation')"
        >
          <span
            class="i-lucide-message-circle size-[0.9375rem] text-n-slate-11"
          />{{ $t('SALES_PIPELINE.OPEN_CHAT') }}
        </MenuItem>
        <MenuItem chat-menu @click="chooseAction('contact')">
          <span
            class="i-lucide-user-round size-[0.9375rem] text-n-slate-11"
          />{{ $t('SALES_PIPELINE.OPEN_CONTACT') }}
        </MenuItem>
        <template v-if="isOpen && moveStages.length">
          <hr :class="CHAT_ACTION_MENU_SEPARATOR_CLASS" />
          <p class="m-0 px-2.5 py-1 text-xs text-n-slate-11">
            {{ $t('SALES_PIPELINE.MOVE') }}
          </p>
          <MenuItem
            v-for="stage in moveStages"
            :key="stage.id"
            chat-menu
            :disabled="disabled"
            @click="chooseAction('move', stage.id)"
          >
            <StageDot :color="stage.color" />{{ stage.name }}
          </MenuItem>
        </template>
        <hr :class="CHAT_ACTION_MENU_SEPARATOR_CLASS" />
        <template v-if="isOpen">
          <MenuItem chat-menu :disabled="disabled" @click="chooseAction('win')">
            <span class="i-lucide-check size-[0.9375rem] text-n-slate-11" />{{
              $t('SALES_PIPELINE.CARD_WIN')
            }}
          </MenuItem>
          <MenuItem
            chat-menu
            action="delete"
            :disabled="disabled"
            @click="chooseAction('lose')"
          >
            <span class="i-lucide-x size-[0.9375rem]" />{{
              $t('SALES_PIPELINE.CARD_LOSE')
            }}
          </MenuItem>
        </template>
        <MenuItem
          v-else
          chat-menu
          :disabled="disabled"
          @click="chooseAction('reopen')"
        >
          <span
            class="i-lucide-rotate-ccw size-[0.9375rem] text-n-slate-11"
          />{{ $t('SALES_PIPELINE.REOPEN') }}
        </MenuItem>
        <template v-if="canDelete">
          <hr :class="CHAT_ACTION_MENU_SEPARATOR_CLASS" />
          <MenuItem
            chat-menu
            action="delete"
            :disabled="disabled"
            @click="chooseAction('delete')"
          >
            <span class="i-lucide-trash-2 size-[0.9375rem]" />{{
              $t('SALES_PIPELINE.DELETE')
            }}
          </MenuItem>
        </template>
      </div>
    </ContextMenu>
  </article>
</template>
