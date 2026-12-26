<script setup>
import {
  computed,
  onActivated,
  onBeforeUnmount,
  onDeactivated,
  onMounted,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import DataExportsAPI from 'dashboard/api/dataExports';
import Button from 'dashboard/components-next/button/Button.vue';
import SettingsLayout from '../../SettingsLayout.vue';
import BaseSettingsHeader from '../../components/BaseSettingsHeader.vue';
import SettingsHeaderAction from '../../components/SettingsHeaderAction.vue';
import { formatDate, POLL_INTERVAL_MS, statusDotClass } from '../importStatus';
import { useExportColumnLabels } from './useExportColumnLabels';

const { t } = useI18n();
const { labelFor } = useExportColumnLabels();
const route = useRoute();
const router = useRouter();
const request = useAbortableRequest();
const entries = ref([]);
const detail = ref(null);
const capacity = ref(null);
const hasMore = ref(false);
const hasLoadedMore = ref(false);
const loading = ref(true);
const failed = ref(false);
const busyId = ref(null);
const selectedId = computed(() => route.params.dataExportId);
const visibleEntries = computed(() =>
  selectedId.value ? [detail.value].filter(Boolean) : entries.value
);
const active = entry => ['pending', 'processing'].includes(entry.status);
let timer;
let pageActive = false;

const entryRoute = id => ({
  name: 'settings_data_export_show',
  params: { accountId: route.params.accountId, dataExportId: id },
});
const historyRoute = computed(() => ({
  name: 'settings_data_exports',
  params: { accountId: route.params.accountId },
}));

const refresh = async (more = false) => {
  if (request.isPending.value) return;
  failed.value = false;
  try {
    const response = await request.run(signal =>
      selectedId.value
        ? DataExportsAPI.show(selectedId.value, { signal })
        : DataExportsAPI.get(
            more ? { before_id: entries.value.at(-1).id } : {},
            { signal }
          )
    );
    if (!response) return;
    if (selectedId.value) {
      detail.value = response.data;
    } else {
      const merged = new Map(entries.value.map(entry => [entry.id, entry]));
      response.data.payload.forEach(entry => merged.set(entry.id, entry));
      entries.value = [...merged.values()].sort((a, b) => b.id - a.id);
      capacity.value = response.data.capacity;
      if (more || !hasLoadedMore.value) hasMore.value = response.data.has_more;
      if (more) hasLoadedMore.value = true;
    }
  } catch {
    failed.value = true;
  } finally {
    if (!request.isPending.value) loading.value = false;
  }
};

const act = async (entry, action) => {
  if (busyId.value) return;
  const accountId = route.params.accountId;
  busyId.value = entry.id;
  try {
    const response = await DataExportsAPI[action](entry.id);
    if (!pageActive || route.params.accountId !== accountId) return;
    if (action === 'download') {
      window.location.assign(response.data.download_url);
    } else {
      await router.push(entryRoute(response.data.id));
      await refresh();
    }
  } catch (error) {
    useAlert(
      error.response?.status === 409
        ? t('DATA_EXPORTS.CAPACITY_FULL')
        : t('DATA_EXPORTS.ACTION_ERROR')
    );
    await refresh();
  } finally {
    busyId.value = null;
  }
};

const poll = () => {
  if (pageActive && !document.hidden && visibleEntries.value.some(active))
    refresh();
};
const activate = () => {
  if (pageActive) return;
  pageActive = true;
  refresh();
  timer = window.setInterval(poll, POLL_INTERVAL_MS);
  document.addEventListener('visibilitychange', poll);
};
const deactivate = () => {
  pageActive = false;
  window.clearInterval(timer);
  document.removeEventListener('visibilitychange', poll);
  request.abort();
};
watch(
  () => [route.params.accountId, selectedId.value],
  () => {
    request.abort();
    entries.value = [];
    detail.value = null;
    capacity.value = null;
    hasLoadedMore.value = false;
    loading.value = true;
    if (pageActive) refresh();
  }
);
onMounted(activate);
onActivated(activate);
onDeactivated(deactivate);
onBeforeUnmount(deactivate);
</script>

<template>
  <SettingsLayout
    :is-loading="loading"
    :loading-message="t('DATA_EXPORTS.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="t('DATA_EXPORTS.TITLE')"
        :description="t('DATA_EXPORTS.DESCRIPTION')"
      >
        <template #actions>
          <SettingsHeaderAction
            v-if="selectedId"
            intent="secondary"
            mobile-icon="i-lucide-history"
            :label="t('DATA_EXPORTS.HISTORY')"
            @click="router.push(historyRoute)"
          />
          <SettingsHeaderAction
            intent="secondary"
            icon="i-lucide-refresh-cw"
            :label="t('DATA_EXPORTS.REFRESH')"
            :is-loading="request.isPending.value"
            @click="refresh()"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <div class="flex flex-col gap-4">
        <p v-if="capacity" class="text-body-main text-n-slate-11">
          {{
            t('DATA_EXPORTS.CAPACITY', {
              used: capacity.in_use,
              limit: capacity.limit,
            })
          }}
        </p>
        <div
          v-if="failed"
          role="alert"
          class="flex flex-wrap items-center justify-between gap-3 rounded-lg border border-n-weak p-4 text-n-slate-12"
        >
          <p>{{ t('DATA_EXPORTS.LOAD_ERROR') }}</p>
          <Button
            intent="secondary"
            :label="t('DATA_EXPORTS.REFRESH')"
            @click="refresh()"
          />
        </div>
        <p
          v-else-if="!visibleEntries.length"
          class="py-12 text-center text-body-main text-n-slate-11"
        >
          {{ t('DATA_EXPORTS.EMPTY') }}
        </p>
        <ul
          v-if="visibleEntries.length"
          class="m-0 list-none divide-y divide-n-weak border-y border-n-weak p-0"
        >
          <li
            v-for="entry in visibleEntries"
            :key="entry.id"
            class="flex flex-col gap-3 py-4 sm:flex-row sm:items-start sm:justify-between"
          >
            <div class="min-w-0 flex-1 space-y-2">
              <RouterLink
                :to="entryRoute(entry.id)"
                class="break-words text-heading-3 ui-link"
              >
                {{ entry.name }}
              </RouterLink>
              <div
                class="flex flex-wrap items-center gap-x-3 gap-y-1 text-body-main text-n-slate-11"
              >
                <span class="inline-flex items-center gap-1.5">
                  <span
                    class="size-2 rounded-full"
                    :class="statusDotClass(entry.status)"
                  />
                  {{ t(`DATA_EXPORTS.STATUS.${entry.status.toUpperCase()}`) }}
                </span>
                <span>{{
                  t(`DATA_EXPORTS.TYPES.${entry.data_type.toUpperCase()}`)
                }}</span>
                <span class="uppercase">{{ entry.file_format }}</span>
                <time :datetime="entry.created_at">{{
                  formatDate(entry.created_at)
                }}</time>
              </div>
              <p
                class="text-body-main tabular-nums text-n-slate-11"
                aria-live="polite"
              >
                {{
                  t(
                    entry.total_records === null
                      ? 'DATA_EXPORTS.PROGRESS_PENDING'
                      : 'DATA_EXPORTS.PROGRESS',
                    {
                      processed: entry.processed_records,
                      total: entry.total_records,
                    }
                  )
                }}
              </p>
              <p v-if="entry.stalled" class="text-body-main text-n-slate-12">
                {{ t('DATA_EXPORTS.STALLED') }}
              </p>
              <p
                v-if="entry.error_message"
                class="break-words text-body-main text-n-ruby-11"
              >
                {{ entry.error_message }}
              </p>
              <p v-if="entry.expires_at" class="text-body-main text-n-slate-11">
                {{
                  t(
                    entry.artifacts_expired_at ||
                      new Date(entry.expires_at) <= new Date()
                      ? 'DATA_EXPORTS.EXPIRED'
                      : 'DATA_EXPORTS.EXPIRES',
                    { date: formatDate(entry.expires_at) }
                  )
                }}
              </p>
              <dl
                v-if="selectedId"
                class="space-y-2 text-body-main text-n-slate-11"
              >
                <div>
                  <dt class="font-medium text-n-slate-12">
                    {{ t('DATA_EXPORTS.COLUMNS') }}
                  </dt>
                  <dd class="m-0 break-words">
                    {{
                      (
                        entry.export_options.columns ||
                        entry.export_options.column_names
                      )
                        .map(column => labelFor(column, entry.data_type))
                        .join(', ')
                    }}
                  </dd>
                </div>
                <div v-if="entry.data_type === 'conversations'">
                  <dt class="font-medium text-n-slate-12">
                    {{ t('DATA_EXPORTS.HISTORY_INCLUDED') }}
                  </dt>
                  <dd class="m-0">
                    {{
                      t(
                        entry.export_options.include_message_history
                          ? 'DATA_EXPORTS.YES'
                          : 'DATA_EXPORTS.NO'
                      )
                    }}
                  </dd>
                </div>
              </dl>
            </div>
            <div class="flex flex-wrap gap-2 sm:justify-end">
              <Button
                v-if="entry.downloadable"
                intent="primary"
                icon="i-lucide-download"
                :label="t('DATA_EXPORTS.DOWNLOAD')"
                :disabled="busyId !== null"
                @click="act(entry, 'download')"
              />
              <Button
                v-if="entry.can_retry"
                intent="secondary"
                :label="t('DATA_EXPORTS.RETRY')"
                :disabled="busyId !== null"
                @click="act(entry, 'retry')"
              />
              <Button
                v-if="entry.can_rerun"
                intent="secondary"
                :label="t('DATA_EXPORTS.RERUN')"
                :disabled="busyId !== null"
                @click="act(entry, 'rerun')"
              />
            </div>
          </li>
        </ul>
        <Button
          v-if="!selectedId && hasMore"
          intent="secondary"
          :label="t('DATA_EXPORTS.LOAD_MORE')"
          :is-loading="request.isPending.value"
          class="self-start"
          @click="refresh(true)"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
