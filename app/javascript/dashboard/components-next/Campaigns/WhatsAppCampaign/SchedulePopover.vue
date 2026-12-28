<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';

import Button from 'dashboard/components-next/button/Button.vue';
import CampaignScheduleFields from '../CampaignScheduleFields.vue';
import { useCampaignTime } from 'dashboard/composables/useCampaignTime';
import Popover from 'dashboard/components-next/popover/Popover.vue';

const props = defineProps({
  original: { type: String, default: '' },
  buttonLabel: {
    type: String,
    required: true,
  },
  confirmLabel: {
    type: String,
    default: '',
  },
  intent: {
    type: String,
    default: 'primary',
  },
  showActions: {
    type: Boolean,
    default: true,
  },
  isDisabled: {
    type: Boolean,
    default: false,
  },
  isLoading: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['confirm']);

const scheduledAt = defineModel({ type: String, default: '' });

const { t } = useI18n();

const popoverRef = ref(null);

const { now, isInvalid } = useCampaignTime();
const refreshMinimum = () => {
  now.value = new Date();
};
const isScheduleInvalid = computed(() =>
  isInvalid(scheduledAt.value, props.original)
);

const handleConfirm = () => {
  refreshMinimum();
  if (isScheduleInvalid.value) return;
  popoverRef.value.hide();
  emit('confirm');
};
</script>

<template>
  <Popover ref="popoverRef" @show="refreshMinimum">
    <Button
      size="sm"
      :intent="intent"
      :label="buttonLabel"
      :disabled="isDisabled"
    />
    <template #content="{ hide }">
      <div class="flex flex-col gap-3.5 p-3.5 w-72">
        <CampaignScheduleFields v-model="scheduledAt" :original="original" />
        <div v-if="showActions" class="flex items-center justify-end gap-2">
          <Button
            intent="secondary"
            size="sm"
            :label="t('CAMPAIGN.WHATSAPP.FORM.SCHEDULE_POPOVER.CANCEL')"
            @click="hide"
          />
          <Button
            intent="primary"
            size="sm"
            :label="confirmLabel"
            :is-loading="isLoading"
            :disabled="isLoading || isScheduleInvalid"
            @click="handleConfirm"
          />
        </div>
      </div>
    </template>
  </Popover>
</template>
