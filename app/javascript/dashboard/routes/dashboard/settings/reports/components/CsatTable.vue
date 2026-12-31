<script setup>
import Avatar from 'next/avatar/Avatar.vue';
import { ref, computed, watch } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useI18n } from 'vue-i18n';

import { messageStamp, dynamicTime } from 'shared/helpers/timeHelper';

import ShowMore from 'dashboard/components/widgets/ShowMore.vue';
import CsatExpandedRow from './CsatExpandedRow.vue';
import CsatEmptyState from './CsatEmptyState.vue';
import ListTable from 'dashboard/components-next/compact-table/ListTable.vue';
import { initialTableState } from 'dashboard/components-next/compact-table/useListTable';
import Button from 'dashboard/components-next/button/Button.vue';

import { CSAT_RATINGS } from 'shared/constants/messages';

const props = defineProps({
  pageIndex: {
    type: Number,
    default: 0,
  },
});

const emit = defineEmits(['pageChange']);
const { t } = useI18n();
const { isCloudFeatureEnabled, isOnChatwootCloud } = useAccount();
const csatResponses = useMapGetter('csat/getCSATResponses');

const isFeatureEnabled = computed(() =>
  isCloudFeatureEnabled('csat_review_notes')
);
const showExpandableRows = computed(
  () => isFeatureEnabled.value || isOnChatwootCloud.value
);
const metrics = useMapGetter('csat/getMetrics');
const uiFlags = useMapGetter('csat/getUIFlags');

const isLoading = computed(() => uiFlags.value.isFetching);

const expandedRows = ref({});

const toggleRow = id => {
  expandedRows.value = {
    ...expandedRows.value,
    [id]: !expandedRows.value[id],
  };
};

const isRowExpanded = id => !!expandedRows.value[id];
const expandedIds = computed(() =>
  Object.keys(expandedRows.value)
    .filter(id => expandedRows.value[id])
    .map(Number)
);

const getRatingData = rating => {
  return CSAT_RATINGS.find(r => r.value === rating) || {};
};

const rows = computed(() => {
  return csatResponses.value.map(response => ({
    id: response.id,
    contact: response.contact,
    assignedAgent: response.assigned_agent,
    rating: response.rating,
    ratingLabel: t(getRatingData(response.rating).translationKey),
    feedbackText: response.feedback_message || '',
    conversationId: response.conversation_id,
    csatReviewNotes: response.csat_review_notes,
    createdAgo: dynamicTime(response.created_at),
    createdAt: messageStamp(response.created_at, 'LLL d yyyy, h:mm a'),
    _original: response,
  }));
});

// The server pages this list, so the page lives in the parent's request.
const state = ref({
  ...initialTableState(),
  page: props.pageIndex + 1,
  perPage: 25,
});
watch(
  () => props.pageIndex,
  index => {
    if (state.value.page !== index + 1)
      state.value = { ...state.value, page: index + 1 };
  }
);
watch(
  () => state.value.page,
  page => {
    if (page - 1 !== props.pageIndex) emit('pageChange', page - 1);
  }
);

const columns = computed(() => [
  {
    key: 'contact',
    label: t('CSAT_REPORTS.TABLE.HEADER.CONTACT_NAME'),
    priority: 'essential',
    minWidth: 20,
    name: true,
    value: row => row.contact?.name || '—',
  },
  {
    key: 'rating',
    label: t('CSAT_REPORTS.TABLE.HEADER.RATING'),
    priority: 'essential',
    minWidth: 9,
    maxWidth: 12,
    value: row => row.ratingLabel,
  },
  {
    key: 'feedbackText',
    label: t('CSAT_REPORTS.TABLE.HEADER.FEEDBACK_TEXT'),
    priority: 'useful',
    minWidth: 14,
    maxWidth: 16,
    grow: true,
    value: row => row.feedbackText,
  },
  {
    key: 'assignedAgent',
    label: t('CSAT_REPORTS.TABLE.HEADER.HANDLED_BY'),
    priority: 'useful',
    minWidth: 10,
    maxWidth: 16,
    value: row => row.assignedAgent?.name,
  },
]);
</script>

<template>
  <ListTable
    v-model:state="state"
    server-side
    :searchable="false"
    :per-page-options="[]"
    :label="t('CSAT_REPORTS.HEADER')"
    :columns="columns"
    :rows="rows"
    :total="metrics.totalResponseCount || 0"
    :count-label="count => t('CSAT_REPORTS.COUNT', count, { n: count })"
    :is-loading="isLoading"
    :expandable="showExpandableRows"
    :expanded-ids="expandedIds"
    :expand-label="t('CSAT_REPORTS.REVIEW_NOTES.TITLE')"
    @toggle-expand="row => toggleRow(row.id)"
  >
    <template #empty>
      <CsatEmptyState
        :title="$t('CSAT_REPORTS.NO_RECORDS')"
        :description="$t('CSAT_REPORTS.NO_RECORDS_DESCRIPTION')"
      />
    </template>
    <template #leading="{ row, size }">
      <Avatar
        :src="row.contact?.thumbnail || ''"
        :name="row.contact?.name || ''"
        :size="size"
        rounded-full
      />
    </template>
    <template #title="{ row }">
      <span class="truncate">{{ row.contact?.name || '—' }}</span>
    </template>
    <template #title-note="{ row }">
      <span
        class="inline-flex shrink-0 items-baseline gap-1 text-xs text-n-slate-11"
        @click.stop
      >
        <a
          :href="`/app/accounts/${$route.params.accountId}/conversations/${row.conversationId}`"
          class="ui-link"
          target="_blank"
          rel="noopener noreferrer nofollow"
        >
          #{{ row.conversationId }}
        </a>
        <span aria-hidden="true">·</span>
        <span :data-tip="row.createdAt">{{ row.createdAgo }}</span>
      </span>
    </template>
    <template #cell-rating="{ row }">
      <span
        class="inline-flex max-w-full items-center rounded-md px-2 py-0.5"
        :style="{ backgroundColor: `${getRatingData(row.rating).color}20` }"
      >
        <span class="truncate font-medium text-n-slate-12">
          {{ row.ratingLabel }}
        </span>
      </span>
    </template>
    <template #cell-feedbackText="{ row }">
      <span v-if="!row.feedbackText" class="block truncate italic">
        {{ $t('CSAT_REPORTS.NO_FEEDBACK') }}
      </span>
      <span v-else class="block truncate text-n-slate-12">
        {{ row.feedbackText }}
      </span>
    </template>
    <template #cell-assignedAgent="{ row }">
      <span
        v-if="row.assignedAgent"
        class="inline-flex min-w-0 items-center gap-2"
      >
        <Avatar
          :name="row.assignedAgent.name"
          :src="row.assignedAgent.thumbnail"
          :size="20"
          rounded-full
        />
        <span class="truncate">{{ row.assignedAgent.name }}</span>
      </span>
      <span v-else class="block truncate italic">
        {{ $t('CSAT_REPORTS.NO_AGENT') }}
      </span>
    </template>
    <template #expanded="{ row }">
      <div
        v-if="row.feedbackText"
        class="flex flex-col gap-1 border-t border-n-container bg-n-background px-5 pt-4 text-sm md:flex-row md:gap-4"
      >
        <span class="shrink-0 text-n-slate-11 md:w-36">
          {{ $t('CSAT_REPORTS.TABLE.HEADER.FEEDBACK_TEXT') }}
        </span>
        <span class="whitespace-pre-line break-words text-n-slate-12">
          {{ row.feedbackText }}
        </span>
      </div>
      <CsatExpandedRow :response="row._original" />
    </template>
    <template #card-status="{ row }">
      <span class="block truncate">
        {{ $t('CSAT_REPORTS.TABLE.HEADER.RATING') }} {{ row.ratingLabel }}
      </span>
      <span class="block truncate">
        {{ $t('CSAT_REPORTS.TABLE.HEADER.HANDLED_BY') }}
        {{ row.assignedAgent?.name || $t('CSAT_REPORTS.NO_AGENT') }}
      </span>
      <div class="mt-2 flex flex-col gap-3">
        <div class="text-sm text-n-slate-12">
          <span v-if="!row.feedbackText" class="text-n-slate-10 italic">
            {{ $t('CSAT_REPORTS.NO_FEEDBACK') }}
          </span>
          <ShowMore v-else :text="row.feedbackText" :limit="100" />
        </div>
        <Button
          v-if="showExpandableRows"
          variant="ghost"
          size="sm"
          class="min-h-11 self-start"
          :icon="
            isRowExpanded(row.id)
              ? 'i-lucide-chevron-up'
              : 'i-lucide-chevron-down'
          "
          :aria-expanded="isRowExpanded(row.id)"
          :label="
            isRowExpanded(row.id)
              ? $t('COMPONENTS.SHOW_MORE_BLOCK.SHOW_LESS')
              : $t('COMPONENTS.SHOW_MORE_BLOCK.SHOW_MORE')
          "
          @click="toggleRow(row.id)"
        />
        <CsatExpandedRow
          v-if="showExpandableRows && isRowExpanded(row.id)"
          :response="row._original"
        />
      </div>
    </template>
  </ListTable>
</template>
