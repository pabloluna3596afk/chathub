<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

import Input from 'dashboard/components-next/input/Input.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import ColorPicker from 'dashboard/components-next/colorpicker/ColorPicker.vue';

const props = defineProps({
  showValidation: { type: Boolean, default: false },
  inboxes: {
    type: Array,
    default: () => [],
  },
  isInboxDisabled: {
    type: Boolean,
    default: false,
  },
});

const title = defineModel('title', { type: String, default: '' });
const color = defineModel('color', { type: String, default: '' });
const inboxId = defineModel('inboxId', {
  type: [Number, String],
  default: null,
});

const { t } = useI18n();

const inboxOptions = computed(() =>
  props.inboxes.map(inbox => ({ value: inbox.id, label: inbox.name }))
);
</script>

<template>
  <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
    <div class="relative min-w-0">
      <Input
        v-model="title"
        :message="
          showValidation && !title.trim()
            ? t('CAMPAIGN.WHATSAPP.FORM.VALIDATION.TITLE')
            : ''
        "
        :message-type="showValidation && !title.trim() ? 'error' : 'info'"
        :label="t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.NAME.LABEL')"
        :placeholder="
          t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.NAME.PLACEHOLDER')
        "
        custom-input-class="!ps-10"
      >
        <template #prefix>
          <div class="absolute start-3 top-8 z-10">
            <ColorPicker
              v-model="color"
              compact
              :label="t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.COLOR')"
            />
          </div>
        </template>
      </Input>
    </div>

    <div class="flex flex-col gap-1">
      <label for="campaign-inbox" class="mb-0.5 text-heading-3 text-n-slate-12">
        {{ t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.INBOX.LABEL') }}
      </label>
      <ComboBox
        id="campaign-inbox"
        v-model="inboxId"
        :options="inboxOptions"
        :disabled="isInboxDisabled"
        :placeholder="
          t('CAMPAIGN.WHATSAPP.FORM.BASIC_SETTINGS.INBOX.PLACEHOLDER')
        "
      />
    </div>
  </div>
</template>
