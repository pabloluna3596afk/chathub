<script setup>
import { computed, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useMediaQuery } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import { relativeDayTimestamp } from 'shared/helpers/timeHelper';
import { useExactTimestamp } from 'shared/composables/useExactTimestamp';
import { getInboxVoiceIcon } from 'dashboard/helper/inbox';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import AudioPlayer from 'dashboard/components-next/audio/AudioPlayer.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import {
  VOICE_CALL_DIRECTION,
  VOICE_CALL_STATUS,
} from 'dashboard/components-next/message/constants';
import CallStatusBadge from './CallStatusBadge.vue';
import { CALL_KIND, getCallKind } from './constants';

const props = defineProps({
  calls: { type: Array, default: () => [] },
  total: { type: Number, default: 0 },
  currentPage: { type: Number, default: 1 },
  pageSize: { type: Number, default: 25 },
  isLoading: { type: Boolean, default: false },
});
const emit = defineEmits(['pageChange']);

const { t } = useI18n();
const route = useRoute();
const exactTimestamp = useExactTimestamp();
// Hidden columns would be lost on a phone: show every row as a card there.
const isPhone = useMediaQuery('(max-width: 767px)');

// The server filters and pages calls: the page is the parent's request.
const state = ref({
  ...initialTableState(),
  page: props.currentPage,
  perPage: props.pageSize,
});
watch(
  () => props.currentPage,
  page => {
    if (state.value.page !== page) state.value = { ...state.value, page };
  }
);
watch(
  () => state.value.page,
  page => {
    if (page !== props.currentPage) emit('pageChange', page);
  }
);

const contactName = call => {
  if (!call.contact) return t('CALLS_PAGE.ROW.DELETED_CONTACT');
  return (call.contact.name || call.contact.phoneNumber || '').replace(
    /^\+/,
    ''
  );
};

const agentActionLabel = call => {
  if (!call.agent) return '';
  const kind = getCallKind(call);
  if (kind === CALL_KIND.OUTGOING) return t('CALLS_PAGE.ROW.DIALED_BY');
  if (kind === CALL_KIND.INCOMING) return t('CALLS_PAGE.ROW.PICKED_BY');
  if (kind === CALL_KIND.ONGOING) {
    return call.direction === VOICE_CALL_DIRECTION.OUTBOUND
      ? t('CALLS_PAGE.ROW.DIALED_BY')
      : t('CALLS_PAGE.ROW.PICKED_BY');
  }
  return '';
};

const resultLabel = call => {
  const kind = getCallKind(call);
  if (kind === CALL_KIND.MISSED) return t('CALLS_PAGE.ROW.NO_AGENT');
  if (kind === CALL_KIND.NO_REPLY) {
    return t('CALLS_PAGE.ROW.NO_CONTACT_ANSWER');
  }
  if (kind === CALL_KIND.FAILED) return t('CALLS_PAGE.ROW.FAILED');
  if (kind === CALL_KIND.ONGOING) {
    return call.status === VOICE_CALL_STATUS.RINGING
      ? t('CALLS_PAGE.ROW.RINGING')
      : t('CALLS_PAGE.ROW.IN_PROGRESS');
  }
  return t('CALLS_PAGE.ROW.ANSWERED');
};

const providerIcon = call =>
  getInboxVoiceIcon(call.inbox.channelType, call.inbox.medium);

const createdAtLabel = call =>
  relativeDayTimestamp(call.createdAt, t('CALLS_PAGE.ROW.YESTERDAY'));

const conversationRoute = call => ({
  name: 'inbox_conversation',
  params: {
    accountId: route.params.accountId,
    conversation_id: call.conversation.displayId,
  },
  query: { messageId: call.messageId },
});

const columns = computed(() => [
  {
    key: 'contact',
    label: t('CALLS_PAGE.TABLE.CONTACT'),
    priority: 'essential',
    minWidth: 12,
    name: true,
    value: contactName,
  },
  {
    key: 'status',
    label: t('CALLS_PAGE.TABLE.STATUS'),
    priority: 'essential',
    minWidth: 9,
    maxWidth: 12,
    value: call => t(`CALLS_PAGE.STATUS.${getCallKind(call).toUpperCase()}`),
  },
  {
    key: 'agent',
    label: t('CALLS_PAGE.TABLE.AGENT'),
    priority: 'useful',
    minWidth: 14,
    maxWidth: 16,
    value: call =>
      call.agent
        ? `${agentActionLabel(call)} ${call.agent.name}`.trim()
        : resultLabel(call),
  },
  {
    key: 'recording',
    label: t('CALLS_PAGE.TABLE.RECORDING'),
    priority: 'useful',
    minWidth: 14,
    maxWidth: 16,
  },
  {
    key: 'inbox',
    label: t('CALLS_PAGE.TABLE.INBOX'),
    priority: 'extra',
    minWidth: 10,
    maxWidth: 16,
    value: call => call.inbox.name,
  },
  {
    key: 'conversation',
    label: t('CALLS_PAGE.TABLE.CONVERSATION'),
    priority: 'useful',
    minWidth: 8,
    maxWidth: 12,
    value: call => `#${call.conversation.displayId}`,
  },
  {
    key: 'date',
    label: t('CALLS_PAGE.TABLE.DATE'),
    priority: 'useful',
    minWidth: 8,
    maxWidth: 12,
    tabular: true,
    value: createdAtLabel,
  },
]);
</script>

<template>
  <ListTable
    v-model:state="state"
    server-side
    :searchable="false"
    :per-page-options="[]"
    :label="$t('CALLS_PAGE.HEADER')"
    :columns="columns"
    :rows="calls"
    :total="total"
    :is-loading="isLoading"
    :count-label="count => $t('CALLS_PAGE.COUNT', { n: count })"
    :empty-message="$t('CALLS_PAGE.EMPTY_STATE')"
    :row-label="contactName"
    :stacked="isPhone"
  >
    <template #title="{ row }">
      <span class="inline-flex min-w-0 items-center gap-2">
        <Avatar
          :src="row.contact?.avatar"
          :name="contactName(row)"
          :size="24"
          rounded-full
        />
        <span class="truncate">{{ contactName(row) }}</span>
      </span>
    </template>
    <template #cell-status="{ row }">
      <CallStatusBadge :kind="getCallKind(row)" />
    </template>
    <template #cell-agent="{ row }">
      <span v-if="row.agent" class="inline-flex min-w-0 items-center gap-1.5">
        <span v-if="agentActionLabel(row)" class="shrink-0 text-n-slate-10">
          {{ agentActionLabel(row) }}
        </span>
        <Avatar
          :src="row.agent.avatar"
          :name="row.agent.name"
          :size="20"
          rounded-full
        />
        <span class="truncate">{{ row.agent.name }}</span>
      </span>
      <span v-else class="truncate text-n-slate-10">
        {{ resultLabel(row) }}
      </span>
    </template>
    <template #cell-recording="{ row }">
      <AudioPlayer
        v-if="row.recordingUrl"
        :src="row.recordingUrl"
        :fallback-duration="row.durationSeconds || 0"
        class="min-w-0"
      />
    </template>
    <template #cell-inbox="{ row }">
      <span class="inline-flex min-w-0 items-center gap-1">
        <Icon :icon="providerIcon(row)" class="size-4 shrink-0" />
        <span class="truncate">{{ row.inbox.name }}</span>
      </span>
    </template>
    <template #cell-conversation="{ row }">
      <RouterLink :to="conversationRoute(row)" class="ui-link">
        {{ `#${row.conversation.displayId}` }}
      </RouterLink>
    </template>
    <template #cell-date="{ row }">
      <span :title="exactTimestamp(row.createdAt)">
        {{ createdAtLabel(row) }}
      </span>
    </template>
    <template #card-status="{ row }">
      <span class="flex items-center gap-2">
        <CallStatusBadge :kind="getCallKind(row)" />
        <RouterLink :to="conversationRoute(row)" class="ui-link">
          {{ `#${row.conversation.displayId}` }}
        </RouterLink>
      </span>
      <span class="block truncate">
        {{
          row.agent
            ? `${agentActionLabel(row)} ${row.agent.name}`
            : resultLabel(row)
        }}
      </span>
      <span class="block truncate">
        {{ row.inbox.name }} · {{ createdAtLabel(row) }}
      </span>
      <AudioPlayer
        v-if="row.recordingUrl"
        :src="row.recordingUrl"
        :fallback-duration="row.durationSeconds || 0"
        class="mt-1"
      />
    </template>
  </ListTable>
</template>
