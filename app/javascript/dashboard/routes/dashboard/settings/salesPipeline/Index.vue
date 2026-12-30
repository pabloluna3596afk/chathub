<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { ROW_ACTIONS_VISIBILITY } from 'dashboard/components-next/compact-table/rowActions';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAccount } from 'dashboard/composables/useAccount';
import { salesErrorText } from 'dashboard/helper/salesError';
import { CRM_RAISED_SURFACE } from 'dashboard/helper/crmSurface';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import DraggableReorderList from 'dashboard/components-next/DraggableReorderList/DraggableReorderList.vue';
import LoadErrorNotice from 'dashboard/components-next/LoadErrorNotice.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import StageBadge from 'dashboard/components-next/SalesPipeline/StageBadge.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import ActivatePanel from './ActivatePanel.vue';
import StageDialog from './StageDialog.vue';
import DeleteStageDialog from './DeleteStageDialog.vue';
import LostReasonDialog from './LostReasonDialog.vue';

const route = useRoute();
const router = useRouter();
const store = useStore();
const { t } = useI18n();
const { isAdmin } = useAdmin();
const { isCloudFeatureEnabled } = useAccount();
const accountId = computed(() => Number(route.params.accountId));
const stages = useMapGetter('opportunities/getStages');
const reasons = useMapGetter('opportunities/getLostReasons');
const settings = useMapGetter('opportunities/getSettings');
const calendarEnabled = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.CALENDAR)
);
const activated = useMapGetter('opportunities/isActivated');
const ui = useMapGetter('opportunities/getUIFlags');
const inboxes = useMapGetter('inboxes/getInboxes');
const stageDialog = ref(null);
const deleteDialog = ref(null);
const reasonDialog = ref(null);
const reasonDeleteDialog = ref(null);
const selectedStage = ref(null);
const selectedReason = ref(null);
const saving = ref(false);
const mutationError = ref('');
const activateError = ref('');
const loadError = ref(null);
const pageLoading = ref(true);
const activeInboxIds = ref([]);
const reentryDays = ref(7);
const appointmentStageId = ref(null);
const settingsDirty = computed(
  () =>
    JSON.stringify([...activeInboxIds.value].sort((a, b) => a - b)) !==
      JSON.stringify(
        [...(settings.value.autoCreateInboxIds || [])]
          .map(Number)
          .sort((a, b) => a - b)
      ) ||
    Number(reentryDays.value) !== Number(settings.value.reentryDays || 7) ||
    (calendarEnabled.value &&
      appointmentStageId.value !== (settings.value.appointmentStageId ?? null))
);
let fetchGeneration = 0;
const openStages = computed(() =>
  stages.value.filter(stage => stage.kind === 'open')
);
const appointmentStageOptions = computed(() => [
  { value: null, label: t('SALES_PIPELINE.SETTINGS.AUTO.APPOINTMENT_NONE') },
  ...openStages.value.map(stage => ({
    value: Number(stage.id),
    label: stage.name,
  })),
]);
const draggableStages = computed(() =>
  openStages.value.map((stage, index) => ({ ...stage, position: index * 10 }))
);
const terminalStages = computed(() =>
  stages.value.filter(stage => stage.kind !== 'open')
);
const activeReasons = computed(() =>
  reasons.value.filter(reason => !reason.archived)
);
const inboxOptions = computed(() =>
  inboxes.value.map(inbox => ({ value: Number(inbox.id), label: inbox.name }))
);
const loading = computed(
  () => pageLoading.value || ui.value.isFetchingPipeline
);
const failure = computed(() => loadError.value || ui.value.error);

const syncSettings = () => {
  activeInboxIds.value = (settings.value.autoCreateInboxIds || []).map(Number);
  reentryDays.value = Number(settings.value.reentryDays || 7);
  appointmentStageId.value = settings.value.appointmentStageId ?? null;
};

const fetchData = async () => {
  const requestAccountId = accountId.value;
  fetchGeneration += 1;
  const generation = fetchGeneration;
  pageLoading.value = true;
  loadError.value = null;
  mutationError.value = '';
  activateError.value = '';
  try {
    await store.dispatch('opportunities/setAccount', requestAccountId);
    if (generation !== fetchGeneration) return;
    await Promise.all([
      store.dispatch('accounts/get', { accountId: requestAccountId }),
      store.dispatch('inboxes/get'),
    ]);
    if (generation !== fetchGeneration) return;
    await store.dispatch('opportunities/fetchPipeline', {
      accountId: requestAccountId,
    });
    if (generation !== fetchGeneration) return;
    syncSettings();
  } catch (error) {
    if (generation === fetchGeneration) loadError.value = error;
  } finally {
    if (generation === fetchGeneration) pageLoading.value = false;
  }
};

onMounted(fetchData);

watch(accountId, async () => {
  selectedStage.value = null;
  selectedReason.value = null;
  activeInboxIds.value = [];
  reentryDays.value = 7;
  appointmentStageId.value = null;
  mutationError.value = '';
  activateError.value = '';
  await fetchData();
});
const errorText = error =>
  salesErrorText(error, t, 'SALES_PIPELINE.SETTINGS.ERROR');
const saveSettings = async () => {
  if (saving.value) return;
  if (
    !Number.isInteger(Number(reentryDays.value)) ||
    Number(reentryDays.value) < 1 ||
    Number(reentryDays.value) > 90
  ) {
    mutationError.value = t('SALES_PIPELINE.SETTINGS.AUTO.REENTRY_ERROR');
    return;
  }
  mutationError.value = '';
  saving.value = true;
  try {
    await store.dispatch('opportunities/updateSettings', {
      accountId: accountId.value,
      payload: {
        auto_create_inbox_ids: activeInboxIds.value.map(Number),
        reentry_days: Number(reentryDays.value),
        ...(calendarEnabled.value
          ? { appointment_stage_id: appointmentStageId.value }
          : {}),
      },
    });
    syncSettings();
  } catch (error) {
    mutationError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};

const activate = async inboxIds => {
  if (saving.value) return;
  activateError.value = '';
  saving.value = true;
  try {
    await store.dispatch('opportunities/activate', {
      accountId: accountId.value,
      payload: { auto_create_inbox_ids: inboxIds.map(Number) },
    });
    syncSettings();
  } catch (error) {
    activateError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};

const saveStage = async payload => {
  if (saving.value) return;
  mutationError.value = '';
  saving.value = true;
  try {
    if (selectedStage.value) {
      await store.dispatch('opportunities/updateStage', {
        accountId: accountId.value,
        id: selectedStage.value.id,
        payload,
      });
    } else {
      await store.dispatch('opportunities/createStage', {
        accountId: accountId.value,
        payload,
      });
    }
    stageDialog.value.close();
    selectedStage.value = null;
  } catch (error) {
    mutationError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};

const saveReason = async name => {
  if (saving.value) return;
  mutationError.value = '';
  saving.value = true;
  try {
    if (selectedReason.value) {
      await store.dispatch('opportunities/updateLostReason', {
        accountId: accountId.value,
        id: selectedReason.value.id,
        payload: { name },
      });
    } else {
      await store.dispatch('opportunities/createLostReason', {
        accountId: accountId.value,
        payload: { name },
      });
    }
    reasonDialog.value.close();
    selectedReason.value = null;
  } catch (error) {
    mutationError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};

const reorderTo = async ids => {
  if (saving.value) return;
  mutationError.value = '';
  saving.value = true;
  try {
    await store.dispatch('opportunities/reorderStages', {
      accountId: accountId.value,
      ids: ids.map(Number),
    });
  } catch (error) {
    mutationError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};
const saveOrder = async positions => {
  const ordered = draggableStages.value
    .map(stage => ({
      ...stage,
      position: positions[stage.id] ?? stage.position,
    }))
    .sort((first, second) => first.position - second.position)
    .map(stage => stage.id);
  await reorderTo(ordered);
};
const moveStage = async (stage, direction) => {
  const index = openStages.value.findIndex(item => item.id === stage.id);
  const nextIndex = index + direction;
  if (nextIndex < 0 || nextIndex >= openStages.value.length) return;
  const ordered = openStages.value.map(item => item.id);
  [ordered[index], ordered[nextIndex]] = [ordered[nextIndex], ordered[index]];
  await reorderTo(ordered);
};
const removeStage = async moveToStageId => {
  if (saving.value) return;
  mutationError.value = '';
  saving.value = true;
  try {
    await store.dispatch('opportunities/deleteStage', {
      accountId: accountId.value,
      id: selectedStage.value.id,
      moveToStageId,
    });
    deleteDialog.value.close();
    selectedStage.value = null;
  } catch (error) {
    mutationError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};
const removeReason = reason => {
  selectedReason.value = reason;
  reasonDeleteDialog.value.open();
};
const confirmRemoveReason = async () => {
  if (saving.value) return;
  mutationError.value = '';
  saving.value = true;
  try {
    await store.dispatch('opportunities/deleteLostReason', {
      accountId: accountId.value,
      id: selectedReason.value.id,
    });
    reasonDeleteDialog.value.close();
    selectedReason.value = null;
  } catch (error) {
    mutationError.value = errorText(error);
  } finally {
    saving.value = false;
  }
};
const ROW =
  'group/row flex min-w-0 flex-wrap items-center gap-x-3 gap-y-1 rounded-lg px-2 py-1 text-[0.8125rem] leading-[1.125rem] hover:bg-n-alpha-1';
// Fixed columns keep texts and actions lined up between stages.
const STAGE_ROW = `${ROW} sm:grid sm:grid-cols-[10rem_7.5rem_minmax(0,1fr)_5rem_9rem]`;
const countText = stage =>
  t('SALES_PIPELINE.SETTINGS.STAGES.COUNT', {
    count: stage.opportunitiesCount || 0,
  });
const staleText = stage =>
  stage.staleAfterDays
    ? t('SALES_PIPELINE.SETTINGS.STAGES.STALE_ON', {
        days: stage.staleAfterDays,
        count: stage.staleAfterDays,
      })
    : t('SALES_PIPELINE.SETTINGS.STAGES.STALE_OFF');
const tooltip = content => ({
  content,
  popperClass: CHAT_ACTION_TOOLTIP_CLASS,
});
const goToSales = () =>
  router.push({
    name: 'sales_dashboard_index',
    params: { accountId: accountId.value },
  });
</script>

<template>
  <SettingsLayout>
    <UnsavedChangesGuard
      :has-unsaved-changes="activated && settingsDirty && !loading"
    />
    <template #header>
      <BaseSettingsHeader
        :title="t('SALES_PIPELINE.SETTINGS.TITLE')"
        :description="t('SALES_PIPELINE.SETTINGS.DESCRIPTION')"
      >
        <template #actions>
          <div
            v-if="activated && settingsDirty && !loading"
            class="flex items-center gap-2"
          >
            <Button
              intent="secondary"
              :label="t('SALES_PIPELINE.DISCARD')"
              :disabled="saving"
              @click="syncSettings"
            />
            <Button
              intent="primary"
              :label="t('SALES_PIPELINE.SETTINGS.SAVE')"
              :disabled="saving"
              :is-loading="saving"
              @click="saveSettings"
            />
          </div>
        </template>
      </BaseSettingsHeader>
    </template>
    <div class="flex min-w-0 flex-col gap-5 pb-8">
      <Spinner v-if="loading" class="mx-auto my-12 text-n-slate-10" />
      <LoadErrorNotice
        v-else-if="failure"
        :title="t('SALES_PIPELINE.SETTINGS.LOAD_ERROR')"
        :retry-label="t('SALES_PIPELINE.SETTINGS.RETRY')"
        @retry="fetchData"
      />
      <ActivatePanel
        v-else-if="!activated && isAdmin"
        :inboxes="inboxes"
        :is-loading="saving"
        :error="activateError"
        @activate="activate"
      />
      <section
        v-else-if="!activated"
        class="rounded-lg border border-n-weak p-4"
      >
        <p class="text-body-main text-n-slate-11">
          {{ t('SALES_PIPELINE.SETTINGS.NOT_ACTIVE_AGENT') }}
        </p>
        <Button
          class="mt-3"
          intent="secondary"
          :label="t('SALES_PIPELINE.SETTINGS.GO_TO_SALES')"
          @click="goToSales"
        />
      </section>
      <template v-else>
        <section
          class="flex min-w-0 flex-col gap-3 rounded-lg border border-n-weak p-3.5"
        >
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 class="text-heading-2 text-n-slate-12">
                {{ t('SALES_PIPELINE.SETTINGS.STAGES.TITLE') }}
              </h2>
              <p class="mt-1 text-sm text-n-slate-11">
                {{ t('SALES_PIPELINE.SETTINGS.STAGES.LIMIT') }}
              </p>
            </div>
            <Button
              intent="secondary"
              icon="i-lucide-plus"
              :label="t('SALES_PIPELINE.SETTINGS.STAGES.ADD')"
              :disabled="openStages.length >= 7 || saving"
              @click="
                selectedStage = null;
                stageDialog.open(null);
              "
            />
          </div>
          <p v-if="mutationError" role="alert" class="text-sm text-n-ruby-11">
            {{ mutationError }}
          </p>
          <div class="flex flex-col gap-0.5">
            <DraggableReorderList
              gap-class="space-y-0.5"
              :items="draggableStages"
              :disabled="saving"
              @reorder="saveOrder"
            >
              <template #item="{ item, index }">
                <div :class="STAGE_ROW">
                  <span class="sr-only">{{
                    t('SALES_PIPELINE.SETTINGS.STAGES.POSITION', {
                      position: index + 1,
                    })
                  }}</span>
                  <span class="flex min-w-0 max-sm:flex-1"
                    ><StageBadge :stage="item"
                  /></span>
                  <span
                    class="hidden max-sm:order-2 max-sm:block max-sm:basis-full"
                  />
                  <span class="text-n-slate-11 max-sm:order-3">{{
                    countText(item)
                  }}</span>
                  <span class="text-n-slate-11 max-sm:order-3">{{
                    staleText(item)
                  }}</span>
                  <span class="text-xs text-n-slate-11 max-sm:order-3">
                    {{
                      item.systemKey
                        ? t('SALES_PIPELINE.SETTINGS.STAGES.AUTOMATIC')
                        : ''
                    }}
                  </span>
                  <div
                    class="ms-auto flex shrink-0 max-sm:order-1 items-center justify-end gap-1"
                    :class="[
                      ROW_ACTIONS_VISIBILITY,
                      item.systemKey ? 'pe-9' : '',
                    ]"
                  >
                    <Button
                      v-tooltip.bottom="
                        tooltip(
                          t('SALES_PIPELINE.SETTINGS.MOVE_UP', {
                            name: item.name,
                          })
                        )
                      "
                      intent="tertiary"
                      size="sm"
                      :aria-label="
                        t('SALES_PIPELINE.SETTINGS.MOVE_UP', {
                          name: item.name,
                        })
                      "
                      :disabled="index === 0 || saving"
                      icon="i-lucide-arrow-up"
                      @click="moveStage(item, -1)"
                    />
                    <Button
                      v-tooltip.bottom="
                        tooltip(
                          t('SALES_PIPELINE.SETTINGS.MOVE_DOWN', {
                            name: item.name,
                          })
                        )
                      "
                      intent="tertiary"
                      size="sm"
                      :aria-label="
                        t('SALES_PIPELINE.SETTINGS.MOVE_DOWN', {
                          name: item.name,
                        })
                      "
                      :disabled="index === openStages.length - 1 || saving"
                      icon="i-lucide-arrow-down"
                      @click="moveStage(item, 1)"
                    />
                    <Button
                      v-tooltip.bottom="
                        tooltip(t('SALES_PIPELINE.SETTINGS.EDIT'))
                      "
                      intent="tertiary"
                      size="sm"
                      icon="i-lucide-pencil"
                      :aria-label="
                        t('SALES_PIPELINE.SETTINGS.EDIT_ITEM', {
                          name: item.name,
                        })
                      "
                      :disabled="saving"
                      @click="
                        selectedStage = item;
                        stageDialog.open(item);
                      "
                    />
                    <Button
                      v-if="!item.systemKey"
                      v-tooltip.bottom="
                        tooltip(t('SALES_PIPELINE.SETTINGS.DELETE'))
                      "
                      intent="tertiary"
                      size="sm"
                      icon="i-lucide-trash"
                      class="hover:enabled:text-n-ruby-11 hover:enabled:bg-n-ruby-2"
                      :aria-label="
                        t('SALES_PIPELINE.SETTINGS.DELETE_ITEM', {
                          name: item.name,
                        })
                      "
                      :disabled="saving"
                      @click="
                        selectedStage = item;
                        deleteDialog.open(item);
                      "
                    />
                  </div>
                </div>
              </template>
              <template #ghost="{ item }">
                <div
                  class="flex items-center rounded-lg px-2 py-1.5"
                  :class="CRM_RAISED_SURFACE"
                >
                  <StageBadge :stage="item" />
                </div>
              </template>
            </DraggableReorderList>
            <div
              v-for="item in terminalStages"
              :key="item.id"
              :class="STAGE_ROW"
            >
              <span class="flex min-w-0 max-sm:flex-1"
                ><StageBadge :stage="item"
              /></span>
              <span
                class="hidden max-sm:order-2 max-sm:block max-sm:basis-full"
              />
              <span class="text-n-slate-11 max-sm:order-3">{{
                countText(item)
              }}</span>
              <span class="hidden sm:block" />
              <span class="text-xs text-n-slate-11 max-sm:order-3">
                {{ t('SALES_PIPELINE.SETTINGS.STAGES.AUTOMATIC') }}
              </span>
              <div
                class="ms-auto flex shrink-0 max-sm:order-1 justify-end pe-9"
                :class="ROW_ACTIONS_VISIBILITY"
              >
                <Button
                  v-tooltip.bottom="tooltip(t('SALES_PIPELINE.SETTINGS.EDIT'))"
                  intent="tertiary"
                  size="sm"
                  icon="i-lucide-pencil"
                  :aria-label="
                    t('SALES_PIPELINE.SETTINGS.EDIT_ITEM', { name: item.name })
                  "
                  :disabled="saving"
                  @click="
                    selectedStage = item;
                    stageDialog.open(item);
                  "
                />
              </div>
            </div>
          </div>
        </section>

        <section
          class="flex min-w-0 flex-col gap-3 rounded-lg border border-n-weak p-3.5"
        >
          <div class="flex flex-wrap items-start justify-between gap-2">
            <div>
              <h2 class="text-heading-2 text-n-slate-12">
                {{ t('SALES_PIPELINE.SETTINGS.REASONS.TITLE') }}
              </h2>
              <p class="mt-1 text-sm text-n-slate-11">
                {{ t('SALES_PIPELINE.SETTINGS.REASONS.ARCHIVED_NOTE') }}
              </p>
              <p class="mt-1 text-sm text-n-slate-11">
                {{ t('SALES_PIPELINE.SETTINGS.REASONS.LIMIT') }}
              </p>
            </div>
            <Button
              intent="secondary"
              icon="i-lucide-plus"
              :label="t('SALES_PIPELINE.SETTINGS.REASONS.ADD')"
              :disabled="activeReasons.length >= 20 || saving"
              @click="
                selectedReason = null;
                reasonDialog.open(null);
              "
            />
          </div>
          <ul class="m-0 flex list-none flex-col gap-0.5 p-0">
            <li v-for="reason in activeReasons" :key="reason.id" :class="ROW">
              <span class="min-w-0 flex-1 break-words text-n-slate-12">{{
                reason.name
              }}</span>
              <div
                class="flex shrink-0 items-center gap-1"
                :class="ROW_ACTIONS_VISIBILITY"
              >
                <Button
                  v-tooltip.bottom="tooltip(t('SALES_PIPELINE.SETTINGS.EDIT'))"
                  intent="tertiary"
                  size="sm"
                  icon="i-lucide-pencil"
                  :aria-label="
                    t('SALES_PIPELINE.SETTINGS.EDIT_ITEM', {
                      name: reason.name,
                    })
                  "
                  :disabled="saving"
                  @click="
                    selectedReason = reason;
                    reasonDialog.open(reason);
                  "
                />
                <Button
                  v-tooltip.bottom="
                    tooltip(t('SALES_PIPELINE.SETTINGS.DELETE'))
                  "
                  intent="tertiary"
                  size="sm"
                  icon="i-lucide-trash"
                  class="hover:enabled:text-n-ruby-11 hover:enabled:bg-n-ruby-2"
                  :aria-label="
                    t('SALES_PIPELINE.SETTINGS.DELETE_ITEM', {
                      name: reason.name,
                    })
                  "
                  :disabled="saving"
                  @click="removeReason(reason)"
                />
              </div>
            </li>
            <li
              v-if="!activeReasons.length"
              class="px-2 py-1.5 text-[0.8125rem] text-n-slate-11"
            >
              {{ t('SALES_PIPELINE.SETTINGS.REASONS.EMPTY') }}
            </li>
          </ul>
        </section>

        <section
          class="flex min-w-0 flex-col gap-3 rounded-lg border border-n-weak p-3.5"
        >
          <div>
            <h2 class="text-heading-2 text-n-slate-12">
              {{ t('SALES_PIPELINE.SETTINGS.AUTO.TITLE') }}
            </h2>
            <p class="mt-1 text-sm text-n-slate-11">
              {{ t('SALES_PIPELINE.E5.AUTO_NOTE') }}
            </p>
          </div>
          <ComboBox
            v-model="activeInboxIds"
            :disabled="saving"
            chat-menu
            multiple
            :options="inboxOptions"
            :label="t('SALES_PIPELINE.SETTINGS.ACTIVATE.CHANNELS')"
          />
          <Input
            v-model="reentryDays"
            :disabled="saving"
            type="number"
            min="1"
            max="90"
            :label="t('SALES_PIPELINE.SETTINGS.AUTO.REENTRY_LABEL')"
            :help="t('SALES_PIPELINE.E5.REENTRY_HELP')"
          />
          <ComboBox
            v-if="calendarEnabled"
            v-model="appointmentStageId"
            :disabled="saving"
            chat-menu
            :options="appointmentStageOptions"
            :label="t('SALES_PIPELINE.SETTINGS.AUTO.APPOINTMENT')"
          />
          <p v-if="mutationError" role="alert" class="text-sm text-n-ruby-11">
            {{ mutationError }}
          </p>
        </section>
      </template>
    </div>
    <StageDialog
      ref="stageDialog"
      :stage="selectedStage"
      :is-loading="saving"
      :error="mutationError"
      @save="saveStage"
    />
    <DeleteStageDialog
      ref="deleteDialog"
      :stage="selectedStage"
      :stages="stages"
      :is-loading="saving"
      :error="mutationError"
      @delete="removeStage"
    />
    <LostReasonDialog
      ref="reasonDialog"
      :reason="selectedReason"
      :is-loading="saving"
      :error="mutationError"
      @save="saveReason"
    />
    <Dialog
      ref="reasonDeleteDialog"
      compact
      type="alert"
      :title="
        t('SALES_PIPELINE.SETTINGS.REASONS.DELETE_TITLE', {
          name: selectedReason?.name,
        })
      "
      :description="t('SALES_PIPELINE.SETTINGS.REASONS.DELETE_CONFIRM')"
      :confirm-button-label="t('SALES_PIPELINE.SETTINGS.DELETE')"
      :cancel-button-label="t('SALES_PIPELINE.SETTINGS.CANCEL')"
      :is-loading="saving"
      @confirm="confirmRemoveReason"
    />
  </SettingsLayout>
</template>
