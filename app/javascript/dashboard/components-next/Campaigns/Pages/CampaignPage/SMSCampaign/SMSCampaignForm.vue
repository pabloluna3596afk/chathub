<script setup>
import { reactive, computed, watch, ref, useId } from 'vue';
import { useI18n } from 'vue-i18n';
import { useVuelidate } from '@vuelidate/core';
import { required, minLength } from '@vuelidate/validators';
import { useMapGetter } from 'dashboard/composables/store';
import { useDebounceFn } from '@vueuse/core';
import CampaignsAPI from 'dashboard/api/campaigns';
import { getRandomColor } from 'dashboard/helper/labelColor';

import CampaignScheduleFields from '../../../CampaignScheduleFields.vue';
import { useCampaignTime } from 'dashboard/composables/useCampaignTime';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import DialogFormFooter from 'dashboard/components-next/dialog/DialogFormFooter.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import TagMultiSelectComboBox from 'dashboard/components-next/combobox/TagMultiSelectComboBox.vue';
import ColorPicker from 'dashboard/components-next/colorpicker/ColorPicker.vue';
import ColorTintPreview from 'dashboard/components-next/colorpicker/ColorTintPreview.vue';

const props = defineProps({
  selectedCampaign: {
    type: Object,
    default: null,
  },
});

const emit = defineEmits(['submit', 'cancel']);

const { t } = useI18n();
const formId = useId();
const { now, toInput, toInstant, isInvalid } = useCampaignTime();
const originalSchedule = computed(() =>
  props.selectedCampaign?.scheduled_at
    ? new Date(props.selectedCampaign.scheduled_at * 1000).toISOString()
    : ''
);

const formState = {
  uiFlags: useMapGetter('campaigns/getUIFlags'),
  labels: useMapGetter('labels/getLabels'),
  inboxes: useMapGetter('inboxes/getSMSInboxes'),
};

const initialState = {
  title: '',
  color: getRandomColor(),
  message: '',
  inboxId: null,
  scheduledAt: '',
  selectedAudience: [],
};

const state = reactive({ ...initialState });
const audiencePreview = ref({ total: 0, with_phone: 0, eligible: 0 });
const isLoadingPreview = ref(false);

const rules = {
  title: { required, minLength: minLength(1) },
  message: { required, minLength: minLength(1) },
  inboxId: { required },
  scheduledAt: { required },
  selectedAudience: { required },
};

const v$ = useVuelidate(rules, state);

const isCreating = computed(
  () => formState.uiFlags.value.isCreating || formState.uiFlags.value.isUpdating
);

const isEditMode = computed(() => Boolean(props.selectedCampaign?.id));

const mapToOptions = (items, valueKey, labelKey) =>
  items?.map(item => ({
    value: item[valueKey],
    label: item[labelKey],
  })) ?? [];

const audienceList = computed(() =>
  mapToOptions(formState.labels.value, 'id', 'title')
);

const inboxOptions = computed(() =>
  mapToOptions(formState.inboxes.value, 'id', 'name')
);

const getErrorMessage = (field, errorKey) => {
  const baseKey = 'CAMPAIGN.SMS.CREATE.FORM';
  return v$.value[field].$error ? t(`${baseKey}.${errorKey}.ERROR`) : '';
};

const formErrors = computed(() => ({
  title: getErrorMessage('title', 'TITLE'),
  message: getErrorMessage('message', 'MESSAGE'),
  inbox: getErrorMessage('inboxId', 'INBOX'),
  audience: getErrorMessage('selectedAudience', 'AUDIENCE'),
}));

const isSubmitDisabled = computed(
  () =>
    v$.value.$invalid || isInvalid(state.scheduledAt, originalSchedule.value)
);

const isDraftDisabled = computed(
  () => !state.title?.trim() || !state.inboxId || isCreating.value
);

const resetState = () => {
  Object.assign(state, {
    ...initialState,
    color: getRandomColor(),
  });
  audiencePreview.value = { total: 0, with_phone: 0, eligible: 0 };
  v$.value.$reset();
};

const handleCancel = () => emit('cancel');

const prepareCampaignDetails = (status = 'active') => ({
  title: state.title,
  color: state.color,
  message: state.message || '',
  inbox_id: state.inboxId,
  scheduled_at: toInstant(state.scheduledAt, originalSchedule.value),
  audience: state.selectedAudience?.map(id => ({
    id,
    type: 'Label',
  })),
  campaign_status: status,
});

const handleSubmit = async () => {
  const isFormValid = await v$.value.$validate();
  now.value = new Date();
  if (!isFormValid || isSubmitDisabled.value) return;

  emit('submit', prepareCampaignDetails('active'));
  resetState();
};

const handleSaveDraft = () => {
  if (isDraftDisabled.value) return;
  emit('submit', prepareCampaignDetails('draft'));
  resetState();
};

const fetchAudiencePreview = useDebounceFn(async () => {
  if (!state.inboxId || !state.selectedAudience?.length) {
    audiencePreview.value = { total: 0, with_phone: 0, eligible: 0 };
    return;
  }

  isLoadingPreview.value = true;
  try {
    const { data } = await CampaignsAPI.previewAudience({
      inboxId: state.inboxId,
      audience: state.selectedAudience.map(id => ({ id, type: 'Label' })),
    });
    audiencePreview.value = data;
  } catch {
    audiencePreview.value = { total: 0, with_phone: 0, eligible: 0 };
  } finally {
    isLoadingPreview.value = false;
  }
}, 300);

watch(
  () => state.inboxId,
  () => fetchAudiencePreview()
);

watch(
  () => [...(state.selectedAudience || [])],
  () => fetchAudiencePreview()
);

watch(
  () => props.selectedCampaign,
  campaign => {
    if (!campaign?.id) {
      resetState();
      return;
    }

    state.title = campaign.title || '';
    state.color = campaign.color || getRandomColor();
    state.message = campaign.message || '';
    state.inboxId = campaign.inbox_id || campaign.inbox?.id || null;
    state.scheduledAt = toInput(campaign.scheduled_at);
    state.selectedAudience = (campaign.audience || []).map(item => item.id);
  },
  { immediate: true }
);
</script>

<template>
  <form :id="formId" class="flex flex-col gap-4" @submit.prevent="handleSubmit">
    <Input
      v-model="state.title"
      :label="t('CAMPAIGN.SMS.CREATE.FORM.TITLE.LABEL')"
      :placeholder="t('CAMPAIGN.SMS.CREATE.FORM.TITLE.PLACEHOLDER')"
      :message="formErrors.title"
      :message-type="formErrors.title ? 'error' : 'info'"
    />

    <div class="flex flex-col gap-1">
      <label class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.SMS.CREATE.FORM.COLOR.LABEL') }}
      </label>
      <ColorPicker v-model="state.color" />
      <ColorTintPreview :color="state.color" :label="state.title" />
    </div>

    <TextArea
      v-model="state.message"
      :label="t('CAMPAIGN.SMS.CREATE.FORM.MESSAGE.LABEL')"
      :placeholder="t('CAMPAIGN.SMS.CREATE.FORM.MESSAGE.PLACEHOLDER')"
      show-character-count
      :message="formErrors.message"
      :message-type="formErrors.message ? 'error' : 'info'"
    />

    <div class="flex flex-col gap-1">
      <label for="inbox" class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.SMS.CREATE.FORM.INBOX.LABEL') }}
      </label>
      <ComboBox
        id="inbox"
        v-model="state.inboxId"
        teleport
        :options="inboxOptions"
        :has-error="!!formErrors.inbox"
        :placeholder="t('CAMPAIGN.SMS.CREATE.FORM.INBOX.PLACEHOLDER')"
        :message="formErrors.inbox"
        class="[&>div>button]:bg-n-alpha-black2 [&>div>button:not(.focused)]:dark:outline-n-weak [&>div>button:not(.focused)]:hover:!outline-n-slate-6"
      />
    </div>

    <div class="flex flex-col gap-1">
      <label for="audience" class="mb-0.5 text-sm font-medium text-n-slate-12">
        {{ t('CAMPAIGN.SMS.CREATE.FORM.AUDIENCE.LABEL') }}
      </label>
      <TagMultiSelectComboBox
        v-model="state.selectedAudience"
        compact
        :options="audienceList"
        :label="t('CAMPAIGN.SMS.CREATE.FORM.AUDIENCE.LABEL')"
        :placeholder="t('CAMPAIGN.SMS.CREATE.FORM.AUDIENCE.PLACEHOLDER')"
        :has-error="!!formErrors.audience"
        :message="formErrors.audience"
        class="[&>div>button]:bg-n-alpha-black2"
      />
      <p
        v-if="state.selectedAudience?.length"
        class="mt-1 text-xs text-n-slate-11"
      >
        <span v-if="isLoadingPreview">
          {{ t('CAMPAIGN.SMS.CREATE.FORM.AUDIENCE.PREVIEW_LOADING') }}
        </span>
        <span v-else>
          {{
            t('CAMPAIGN.SMS.CREATE.FORM.AUDIENCE.PREVIEW', {
              total: audiencePreview.total,
              withPhone: audiencePreview.with_phone,
              eligible: audiencePreview.eligible,
            })
          }}
        </span>
      </p>
    </div>

    <CampaignScheduleFields
      v-model="state.scheduledAt"
      :original="originalSchedule"
    />

    <DialogFormFooter>
      <Button
        variant="faded"
        color="slate"
        type="button"
        :label="t('CAMPAIGN.SMS.CREATE.FORM.BUTTONS.CANCEL')"
        @click="handleCancel"
      />
      <Button
        variant="faded"
        color="slate"
        type="button"
        :label="t('CAMPAIGN.SMS.CREATE.FORM.BUTTONS.SAVE_DRAFT')"
        class="max-md:order-first max-md:!basis-full"
        :is-loading="isCreating"
        :disabled="isDraftDisabled"
        @click="handleSaveDraft"
      />
      <Button
        :label="
          isEditMode
            ? t('CAMPAIGN.SMS.CREATE.FORM.BUTTONS.SCHEDULE')
            : t('CAMPAIGN.SMS.CREATE.FORM.BUTTONS.CREATE')
        "
        type="submit"
        :form="formId"
        :is-loading="isCreating"
        :disabled="isCreating || isSubmitDisabled"
      />
    </DialogFormFooter>
  </form>
</template>
