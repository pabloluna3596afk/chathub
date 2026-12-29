<script setup>
import {
  computed,
  nextTick,
  onActivated,
  onBeforeUnmount,
  onDeactivated,
  reactive,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useDebounceFn, useMediaQuery } from '@vueuse/core';

import { isWhatsAppComplete } from '@chatwoot/utils';
import { CAMPAIGN_TYPES } from 'shared/constants/campaign';
import { CAMPAIGNS_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import { useAlert, useTrack } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import {
  COMPONENT_TYPES,
  buildTemplateParameters,
  normalizeTemplateParameters,
  DEFAULT_CATEGORY,
  DEFAULT_LANGUAGE,
  findComponentByType,
  getTemplateKey,
  isValidTemplateMediaUrl,
  renderTemplatePreview,
} from 'dashboard/helper/templateHelper';
import { useCampaignTime } from 'dashboard/composables/useCampaignTime';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useCampaignAudienceCount } from 'dashboard/composables/useCampaignAudienceCount';
import CampaignsAPI from 'dashboard/api/campaigns';
import { getRandomColor } from 'dashboard/helper/labelColor';
import InboxHealthAPI from 'dashboard/api/inboxHealth';

import Breadcrumb from 'dashboard/components-next/breadcrumb/Breadcrumb.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import SectionCard from 'dashboard/components-next/Campaigns/WhatsAppCampaign/SectionCard.vue';
import BasicSettingsFields from 'dashboard/components-next/Campaigns/WhatsAppCampaign/BasicSettingsFields.vue';
import AudienceFields from 'dashboard/components-next/Campaigns/WhatsAppCampaign/AudienceFields.vue';
import TemplateFields from 'dashboard/components-next/Campaigns/WhatsAppCampaign/TemplateFields.vue';
import AccountInformationCard from 'dashboard/components-next/Campaigns/WhatsAppCampaign/AccountInformationCard.vue';
import MessagePreviewCard from 'dashboard/components-next/Campaigns/WhatsAppCampaign/MessagePreviewCard.vue';
import SchedulePopover from 'dashboard/components-next/Campaigns/WhatsAppCampaign/SchedulePopover.vue';

const { t } = useI18n();
const { now, toInput, toInstant, isInvalid, formatCampaignTime } =
  useCampaignTime();
const route = useRoute();
const isMobile = useMediaQuery('(max-width: 767px)');
const router = useRouter();
const store = useStore();

const campaigns = useMapGetter('campaigns/getWhatsAppCampaigns');
const labels = useMapGetter('labels/getLabels');
const whatsAppInboxes = useMapGetter('inboxes/getWhatsAppInboxes');
const whatsAppTemplates = useMapGetter('inboxes/getFilteredWhatsAppTemplates');
const uiFlags = useMapGetter('campaigns/getUIFlags');

const buildState = () => ({
  title: '',
  color: getRandomColor(),
  inboxId:
    whatsAppInboxes.value.length === 1 ? whatsAppInboxes.value[0].id : null,
  templateId: null,
  processedParams: {},
  audienceIds: [],
  scheduledAt: '',
});

const snapshot = value => JSON.parse(JSON.stringify(value));

const state = reactive(buildState());
const savedState = ref(snapshot(state));
const hydratedId = ref(null);
const healthData = ref(null);
const healthError = ref(false);
const isUploadingMedia = ref(false);
const templateFields = ref(null);

const campaignId = computed(() => route.params.campaignId);
const isEditMode = computed(() => Boolean(campaignId.value));

const campaign = computed(() =>
  campaigns.value.find(record => String(record.id) === String(campaignId.value))
);

watch(whatsAppInboxes, inboxes => {
  if (isEditMode.value || state.inboxId || inboxes.length !== 1) return;
  state.inboxId = inboxes[0].id;
  savedState.value.inboxId = state.inboxId;
});

const templatesFor = inboxId => whatsAppTemplates.value(inboxId);

const templates = computed(() => templatesFor(state.inboxId));

const selectedTemplate = computed(
  () =>
    templates.value.find(item => getTemplateKey(item) === state.templateId) ??
    null
);

const originalSchedule = computed(() =>
  campaign.value?.scheduled_at
    ? new Date(campaign.value.scheduled_at * 1000).toISOString()
    : ''
);
const scheduledInstant = computed(() =>
  toInstant(state.scheduledAt, originalSchedule.value)
);

const applyCampaign = record => {
  const {
    name,
    language,
    processed_params: params,
  } = record.template_params ?? {};
  const template = templatesFor(record.inbox.id).find(
    item => item.name === name && item.language === language
  );

  Object.assign(state, {
    title: record.title,
    color: record.color || getRandomColor(),
    inboxId: record.inbox.id,
    templateId: template ? getTemplateKey(template) : null,
    processedParams: snapshot({
      ...(template ? buildTemplateParameters(template) : {}),
      ...normalizeTemplateParameters(params ?? {}),
    }),
    audienceIds: (record.audience ?? [])
      .filter(item => item.type === 'Label')
      .map(item => item.id),
    scheduledAt: record.scheduled_at ? toInput(record.scheduled_at) : '',
  });
  savedState.value = snapshot(state);
};

const resetForm = () => {
  Object.assign(state, buildState());
  savedState.value = snapshot(state);
  hydratedId.value = null;
};

// Campaign and inbox records land at different times, so hydrate once both are
// available and never again for the same campaign, to avoid clobbering edits.
watch(
  [
    () => route.name,
    campaignId,
    campaign,
    () => whatsAppInboxes.value.length,
    () => uiFlags.value.hasFetched,
    () => uiFlags.value.isFetching,
  ],
  () => {
    if (
      !['campaigns_whatsapp_new', 'campaigns_whatsapp_edit'].includes(
        route.name
      )
    )
      return;
    const record = campaign.value;
    if (!record) {
      if (hydratedId.value !== null) resetForm();
      if (
        isEditMode.value &&
        uiFlags.value.hasFetched &&
        !uiFlags.value.isFetching
      ) {
        router.replace({ name: 'campaigns_whatsapp_index' });
      }
      return;
    }
    if (['processing', 'completed'].includes(record.campaign_status)) {
      router.replace({ name: 'campaigns_whatsapp_index' });
      return;
    }
    if (!whatsAppInboxes.value.length || hydratedId.value === record.id) return;
    hydratedId.value = record.id;
    applyCampaign(record);
  },
  { immediate: true }
);

const {
  run: runHealthRequest,
  abort: abortHealthRequest,
  isPending: isHealthLoading,
} = useAbortableRequest();
const loadAccountHealth = async () => {
  abortHealthRequest();
  healthData.value = null;
  healthError.value = false;
  if (!state.inboxId) return;
  try {
    await runHealthRequest(async signal => {
      const { data } = await InboxHealthAPI.getHealthStatus(state.inboxId, {
        signal,
      });
      if (!signal.aborted) healthData.value = data;
    });
  } catch {
    healthError.value = true;
  }
};
watch(
  () => state.inboxId,
  () => {
    if (!isEditMode.value) {
      state.templateId = null;
      state.processedParams = {};
    }
    loadAccountHealth();
  },
  { immediate: true }
);

const breadcrumbItems = computed(() => [
  {
    label: t('CAMPAIGN.WHATSAPP.HEADER_TITLE'),
    routeName: 'campaigns_whatsapp_index',
  },
  {
    label: isEditMode.value
      ? campaign.value?.title
      : t('CAMPAIGN.WHATSAPP.FORM.CREATE_TITLE'),
  },
]);

const isTemplateComplete = computed(
  () =>
    !!selectedTemplate.value &&
    !isUploadingMedia.value &&
    isWhatsAppComplete(selectedTemplate.value, state.processedParams) &&
    (state.processedParams.buttons ?? []).every(
      button => !button || !!button.parameter
    ) &&
    isValidTemplateMediaUrl(state.processedParams.header?.media_url)
);

const isValid = computed(
  () =>
    !!state.title.trim() &&
    !!state.inboxId &&
    state.audienceIds.length > 0 &&
    isTemplateComplete.value
);

const changedFields = computed(() =>
  Object.keys(state).filter(
    field =>
      JSON.stringify(state[field]) !== JSON.stringify(savedState.value[field])
  )
);
const hasUnsavedChanges = computed(() => changedFields.value.length > 0);
const isDraft = computed(
  () => !isEditMode.value || campaign.value?.campaign_status === 'draft'
);
const canSaveDraft = computed(
  () =>
    hasUnsavedChanges.value &&
    !!state.title.trim() &&
    !!state.inboxId &&
    !isUploadingMedia.value
);

const audiencePayload = computed(() =>
  state.audienceIds.map(id => ({ id, type: 'Label' }))
);

const templatePayload = computed(() => {
  const template = selectedTemplate.value;
  const bodyText =
    findComponentByType(template, COMPONENT_TYPES.BODY)?.text ?? '';

  return {
    message: renderTemplatePreview(bodyText, state.processedParams.body ?? {}),
    template_params: {
      name: template.name,
      namespace: template.namespace ?? '',
      category: template.category ?? DEFAULT_CATEGORY,
      language: template.language ?? DEFAULT_LANGUAGE,
      processed_params: state.processedParams,
    },
  };
});

const changedPayload = computed(() => {
  const payload = {};
  const fields = { title: 'title', color: 'color', inboxId: 'inbox_id' };
  Object.entries(fields).forEach(([field, key]) => {
    if (changedFields.value.includes(field)) payload[key] = state[field];
  });
  if (changedFields.value.includes('audienceIds'))
    payload.audience = audiencePayload.value;
  if (
    changedFields.value.some(field =>
      ['templateId', 'processedParams'].includes(field)
    )
  ) {
    Object.assign(
      payload,
      selectedTemplate.value
        ? templatePayload.value
        : { message: '', template_params: {} }
    );
  }
  if (changedFields.value.includes('scheduledAt')) {
    payload.scheduled_at = state.scheduledAt ? scheduledInstant.value : null;
  }
  return payload;
});

const scheduleButtonLabel = computed(() => {
  if (isDraft.value || !state.scheduledAt)
    return t('CAMPAIGN.WHATSAPP.FORM.SCHEDULE');

  const date = scheduledInstant.value
    ? formatCampaignTime(scheduledInstant.value)
    : '';

  return t('CAMPAIGN.WHATSAPP.FORM.SCHEDULED_FOR', { date });
});

const isScheduleInPast = computed(() =>
  isInvalid(state.scheduledAt, originalSchedule.value)
);
const canSave = computed(() => isValid.value && !isScheduleInPast.value);

onActivated(() => {
  if (!isEditMode.value) resetForm();
});

const handleBreadcrumbClick = ({ routeName }) =>
  router.push({ name: routeName });

const handleDiscard = () => {
  templateFields.value?.cancelUpload();
  Object.assign(state, snapshot(savedState.value));
};

const handleUpdate = async payload => {
  try {
    await store.dispatch('campaigns/update', {
      id: campaign.value.id,
      ...payload,
    });
    useAlert(t('CAMPAIGN.WHATSAPP.FORM.API.UPDATE_SUCCESS'));
    return true;
  } catch {
    useAlert(t('CAMPAIGN.WHATSAPP.FORM.API.UPDATE_ERROR'));
    return false;
  }
};

const handleCreate = async (scheduledAt, campaignStatus = 'active') => {
  try {
    await store.dispatch('campaigns/create', {
      title: state.title,
      color: state.color,
      campaign_status: campaignStatus,
      inbox_id: state.inboxId,
      audience: audiencePayload.value,
      scheduled_at: scheduledAt,
      ...(selectedTemplate.value ? templatePayload.value : {}),
    });
    useTrack(CAMPAIGNS_EVENTS.CREATE_CAMPAIGN, {
      type: CAMPAIGN_TYPES.ONE_OFF,
    });
    useAlert(t('CAMPAIGN.WHATSAPP.FORM.API.CREATE_SUCCESS'));
    resetForm();
    await nextTick();
    router.push({ name: 'campaigns_whatsapp_index' });
  } catch {
    useAlert(t('CAMPAIGN.WHATSAPP.FORM.API.CREATE_ERROR'));
  }
};

const handleSave = async (activate = false) => {
  now.value = new Date();
  if (isScheduleInPast.value) return;
  const submitted = snapshot(state);
  const payload = snapshot(changedPayload.value);
  if (activate) {
    payload.campaign_status = 'active';
    payload.scheduled_at = scheduledInstant.value;
  }
  if (await handleUpdate(payload)) savedState.value = submitted;
};

const handleSchedule = () => {
  now.value = new Date();
  if (isScheduleInPast.value) return undefined;
  return isEditMode.value
    ? handleSave(true)
    : handleCreate(scheduledInstant.value);
};

const handleSaveDraft = async () => {
  if (!isEditMode.value) return handleCreate(null, 'draft');
  const submitted = snapshot(state);
  const payload = snapshot(changedPayload.value);
  delete payload.scheduled_at;
  if (await handleUpdate(payload)) {
    if (state.scheduledAt === submitted.scheduledAt) state.scheduledAt = '';
    submitted.scheduledAt = '';
    savedState.value = submitted;
  }
  return undefined;
};

const sampleData = ref(null);
const lastPreview = ref(null);
const sampleError = ref(false);
const sampleLoading = ref(false);
const counter = useCampaignAudienceCount();
const audienceSelectionKey = () =>
  JSON.stringify([state.inboxId, state.audienceIds, state.templateId]);
const audiencePreview = computed(() => ({
  ...sampleData.value,
  ...(counter.result.value ?? {}),
  delivery: counter.summary.value,
}));
const hasAudienceError = computed(
  () => sampleError.value || counter.hasError.value
);
const isAudienceLoading = computed(
  () => sampleLoading.value || counter.isCounting.value
);
const sampleRequest = useAbortableRequest();
let isFormActive = true;
const deactivateAudience = () => {
  isFormActive = false;
  sampleRequest.abort();
  sampleLoading.value = false;
};
onBeforeUnmount(deactivateAudience);
onDeactivated(deactivateAudience);
onActivated(() => {
  isFormActive = true;
});
const previewInput = () => ({
  inboxId: state.inboxId,
  campaignId: campaign.value?.id,
  audience: audiencePayload.value,
  templateParams: selectedTemplate.value
    ? {
        name: selectedTemplate.value.name,
        language: selectedTemplate.value.language,
        processed_params: snapshot(state.processedParams),
      }
    : undefined,
});
const loadSample = useDebounceFn(async () => {
  if (!isFormActive || !state.inboxId || !state.audienceIds.length) return;
  const template = selectedTemplate.value;
  try {
    await sampleRequest.run(async signal => {
      try {
        const { data } = await CampaignsAPI.previewAudience(
          { ...previewInput(), previewMode: 'sample' },
          { signal }
        );
        if (signal.aborted) return;
        sampleData.value = data;
        lastPreview.value = {
          selectionKey: audienceSelectionKey(),
          template,
          ...data.template_preview,
        };
      } finally {
        if (!signal.aborted) sampleLoading.value = false;
      }
    });
  } catch {
    sampleError.value = true;
    if (lastPreview.value?.selectionKey !== audienceSelectionKey()) {
      lastPreview.value = null;
    }
  }
}, 80);
watch(
  () => counter.result.value,
  data => {
    if (!lastPreview.value?.contact && data?.template_preview?.contact) {
      lastPreview.value = {
        selectionKey: audienceSelectionKey(),
        template: selectedTemplate.value,
        ...data.template_preview,
      };
    }
  }
);
const refreshAudience = () => {
  sampleRequest.abort();
  sampleError.value = false;
  if (!state.inboxId || !state.audienceIds.length) {
    sampleData.value = null;
    lastPreview.value = null;
    sampleLoading.value = false;
    counter.setInput(null, null);
    return;
  }
  sampleLoading.value = true;
  loadSample();
  const dynamic = JSON.stringify(state.processedParams, (_key, value) =>
    typeof value === 'string' && !/\{\{|\{%/.test(value) ? undefined : value
  );
  const key = JSON.stringify([
    state.inboxId,
    state.audienceIds,
    state.templateId,
    dynamic,
  ]);
  counter.setInput(previewInput(), key);
};
const retryAudience = () => {
  if (sampleError.value) {
    sampleError.value = false;
    sampleLoading.value = true;
    loadSample();
  }
  if (counter.hasError.value) counter.retry();
};
watch(
  () => [
    state.inboxId,
    state.audienceIds,
    state.templateId,
    state.processedParams,
  ],
  refreshAudience,
  { immediate: true, deep: true }
);
const missingFields = computed(() => {
  const fields = [];
  if (!state.title.trim())
    fields.push(t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.NAME.LABEL'));
  if (!state.inboxId)
    fields.push(t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.INBOX.LABEL'));
  if (!state.templateId)
    fields.push(t('CAMPAIGN.WHATSAPP.FORM.TEMPLATE.TITLE'));
  else if (!isTemplateComplete.value)
    fields.push(t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.TEMPLATE_DATA'));
  if (!state.audienceIds.length)
    fields.push(t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.TITLE'));
  return fields.join(', ');
});
</script>

<template>
  <UnsavedChangesGuard
    :has-unsaved-changes="hasUnsavedChanges"
    @discard="handleDiscard"
  />
  <div class="w-full h-full px-3.5 sm:px-6 overflow-y-auto bg-n-surface-1">
    <header
      class="flex items-center justify-between w-full min-h-20 max-w-5xl gap-3 py-4 mx-auto flex-wrap"
    >
      <Breadcrumb
        class="min-w-0 max-w-full max-md:w-full max-md:flex-none"
        :items="breadcrumbItems"
        @click="handleBreadcrumbClick"
      />
      <p
        v-if="!isDraft && state.scheduledAt"
        class="mb-0 w-full text-sm text-n-slate-11 md:hidden"
      >
        {{ scheduleButtonLabel }}
      </p>
      <div class="flex items-center justify-end gap-2 flex-wrap ms-auto">
        <Button
          v-if="isEditMode && isDraft && hasUnsavedChanges"
          intent="secondary"
          size="sm"
          :label="t('CAMPAIGN.WHATSAPP.FORM.DISCARD')"
          :disabled="uiFlags.isUpdating"
          @click="handleDiscard"
        />
        <Button
          v-if="isDraft && canSaveDraft"
          intent="secondary"
          size="sm"
          :label="t('CAMPAIGN.WHATSAPP.CREATE.FORM.BUTTONS.SAVE_DRAFT')"
          :disabled="uiFlags.isCreating || uiFlags.isUpdating"
          :is-loading="uiFlags.isCreating || uiFlags.isUpdating"
          @click="handleSaveDraft"
        />
        <SchedulePopover
          v-model="state.scheduledAt"
          :original="originalSchedule"
          :button-label="
            !isDraft && isMobile
              ? t('CAMPAIGN.WHATSAPP.FORM.SCHEDULE')
              : scheduleButtonLabel
          "
          class="whitespace-nowrap"
          :confirm-label="t('CAMPAIGN.WHATSAPP.FORM.SCHEDULE_POPOVER.CREATE')"
          :intent="isDraft ? 'primary' : 'secondary'"
          :show-actions="isDraft"
          :is-disabled="isDraft && !isValid"
          :is-loading="uiFlags.isCreating || uiFlags.isUpdating"
          @confirm="handleSchedule"
        />
        <div
          v-if="!isDraft && hasUnsavedChanges"
          class="flex items-center gap-2"
        >
          <Button
            intent="secondary"
            size="sm"
            :label="t('CAMPAIGN.WHATSAPP.FORM.DISCARD')"
            :disabled="uiFlags.isUpdating"
            @click="handleDiscard"
          />
          <Button
            intent="primary"
            size="sm"
            :label="t('CAMPAIGN.WHATSAPP.FORM.SAVE')"
            :is-loading="uiFlags.isUpdating"
            :disabled="!canSave || uiFlags.isUpdating"
            @click="handleSave()"
          />
        </div>
        <p
          v-if="isDraft && missingFields"
          class="w-full mb-0 text-end text-label-small text-n-slate-11"
        >
          {{
            t('CAMPAIGN.WHATSAPP.FORM.MISSING_FIELDS', {
              fields: missingFields,
            })
          }}
        </p>
      </div>
    </header>

    <div
      class="grid items-start w-full max-w-5xl grid-cols-1 gap-3.5 pb-6 mx-auto lg:grid-cols-[minmax(0,1.25fr)_minmax(0,1fr)]"
    >
      <div class="flex flex-col gap-3.5">
        <SectionCard :title="t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.TITLE')">
          <BasicSettingsFields
            v-model:title="state.title"
            v-model:color="state.color"
            v-model:inbox-id="state.inboxId"
            :inboxes="whatsAppInboxes"
            :is-inbox-disabled="isEditMode"
            :show-validation="!isDraft"
          />
        </SectionCard>

        <SectionCard :title="t('CAMPAIGN.WHATSAPP.FORM.AUDIENCE.TITLE')">
          <AudienceFields
            v-model="state.audienceIds"
            :labels="labels"
            :is-loading="isAudienceLoading"
            :has-error="hasAudienceError"
            :processed-params="state.processedParams"
            :audience-preview="audiencePreview"
            @retry="retryAudience"
          />
          <p
            v-if="!isDraft && !state.audienceIds.length"
            role="alert"
            class="mb-0 text-sm text-n-ruby-11"
          >
            {{ t('CAMPAIGN.WHATSAPP.FORM.VALIDATION.AUDIENCE') }}
          </p>
        </SectionCard>

        <SectionCard :title="t('CAMPAIGN.WHATSAPP.FORM.TEMPLATE.TITLE')">
          <TemplateFields
            ref="templateFields"
            v-model:template-id="state.templateId"
            v-model:processed-params="state.processedParams"
            :templates="templates"
            :has-inbox="!!state.inboxId"
            :inbox-id="state.inboxId"
            @media-upload-state="isUploadingMedia = $event"
          />
          <p
            v-if="!isDraft && !isTemplateComplete"
            role="alert"
            class="mb-0 text-sm text-n-ruby-11"
          >
            {{ t('CAMPAIGN.WHATSAPP.FORM.VALIDATION.TEMPLATE') }}
          </p>
        </SectionCard>
      </div>

      <div class="flex flex-col gap-3.5 lg:sticky lg:top-3.5 min-w-0">
        <MessagePreviewCard
          :template="lastPreview?.template ?? selectedTemplate"
          :processed-params="lastPreview?.processed_params ?? {}"
          :contact="lastPreview?.contact"
          :is-loading="isAudienceLoading"
          :has-error="hasAudienceError"
          :has-audience="state.audienceIds.length > 0"
        />
        <AccountInformationCard
          :health-data="healthData"
          :has-inbox="!!state.inboxId"
          :is-loading="isHealthLoading"
          :has-error="healthError"
          @retry="loadAccountHealth"
        />
        <Button
          v-if="state.inboxId"
          v-tooltip.bottom="t('CAMPAIGN.WHATSAPP.ATTRIBUTION_NOTICE.BODY')"
          intent="tertiary"
          size="sm"
          icon="i-lucide-info"
          class="self-start"
          :label="t('CAMPAIGN.WHATSAPP.ATTRIBUTION_NOTICE.TITLE')"
        />
      </div>
    </div>
  </div>
</template>
