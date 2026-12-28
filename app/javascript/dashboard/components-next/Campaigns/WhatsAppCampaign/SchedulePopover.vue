<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';

import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Popover from 'dashboard/components-next/popover/Popover.vue';

defineProps({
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

const minDateTime = computed(() => {
  const now = new Date();
  return new Date(now.getTime() - now.getTimezoneOffset() * 60000)
    .toISOString()
    .slice(0, 16);
});

const isScheduleInvalid = computed(
  () =>
    !scheduledAt.value || new Date(scheduledAt.value).getTime() <= Date.now()
);

const handleConfirm = () => {
  popoverRef.value.hide();
  emit('confirm');
};
</script>

<template>
  <Popover ref="popoverRef">
    <Button
      size="sm"
      :intent="intent"
      :label="buttonLabel"
      :disabled="isDisabled"
    />
    <template #content="{ hide }">
      <div class="flex flex-col gap-3.5 p-3.5 w-72">
        <Input
          v-model="scheduledAt"
          type="datetime-local"
          :min="minDateTime"
          :message="
            isScheduleInvalid
              ? t('CAMPAIGN.WHATSAPP.FORM.VALIDATION.SCHEDULE')
              : ''
          "
          :message-type="isScheduleInvalid ? 'error' : 'info'"
          :label="t('CAMPAIGN.WHATSAPP.FORM.SCHEDULE_POPOVER.LABEL')"
        />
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
