<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { CHAT_ACTION_MENU_LABEL_CLASS } from 'dashboard/helper/chatActionMenu';
import { CRM_FIELD_CLASS } from 'dashboard/helper/crmControl';
import { isWhatsappAlertInbox } from '../helpers/proactiveAlerts';

const props = defineProps({
  inbox: { type: Object, required: true },
  workingHoursEnabled: { type: Boolean, required: true },
  timezone: { type: String, required: true },
  disabled: { type: Boolean, default: false },
});
const settings = defineModel({ type: Object, required: true });
const { t } = useI18n();
const update = (key, value) => {
  settings.value = { ...settings.value, [key]: value };
};
const isWhatsapp = computed(() => isWhatsappAlertInbox(props.inbox));
const timezoneLabel = computed(() =>
  props.timezone.split('/').pop().replace(/_/g, ' ')
);
const waitOptions = computed(() =>
  [30, 60, 120, 240].map(minutes => ({
    value: minutes,
    label:
      minutes === 30
        ? t('PROACTIVE_ALERTS.MINUTES', { count: minutes })
        : t(
            minutes === 60 ? 'PROACTIVE_ALERTS.HOUR' : 'PROACTIVE_ALERTS.HOURS',
            {
              count: minutes / 60,
            }
          ),
  }))
);
const windowOptions = computed(() =>
  [60, 120, 240].map(minutes => ({
    value: minutes,
    label: t(
      minutes === 60
        ? 'PROACTIVE_ALERTS.HOUR_BEFORE'
        : 'PROACTIVE_ALERTS.HOURS_BEFORE',
      { count: minutes / 60 }
    ),
  }))
);
</script>

<template>
  <section
    class="mt-4 rounded-xl bg-crm-menu-light px-3.5 py-1 text-crm-menu-text dark:bg-crm-menu-dark dark:text-crm-menu-text-dark"
  >
    <label class="flex min-h-14 items-center justify-between gap-4 py-2">
      <span class="min-w-0">
        <span
          class="block text-[0.8125rem] font-normal leading-4 text-crm-menu-strong dark:text-crm-menu-strong-dark"
        >
          {{ t('PROACTIVE_ALERTS.TITLE') }}
        </span>
        <span
          v-if="settings.enabled"
          class="mt-1 block text-xs leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
        >
          {{
            workingHoursEnabled
              ? t('PROACTIVE_ALERTS.SCHEDULE', { timezone: timezoneLabel })
              : t('PROACTIVE_ALERTS.ANYTIME')
          }}
        </span>
      </span>
      <Switch
        :disabled="disabled"
        :model-value="settings.enabled"
        :aria-label="t('PROACTIVE_ALERTS.TITLE')"
        @update:model-value="update('enabled', $event)"
      />
    </label>
    <div
      v-if="settings.enabled"
      class="divide-y divide-crm-menu-group-line border-t border-crm-menu-group-line dark:divide-crm-menu-group-line-dark dark:border-crm-menu-group-line-dark"
    >
      <div
        class="flex min-h-12 flex-wrap items-center justify-between gap-3 py-2"
      >
        <span
          :class="CHAT_ACTION_MENU_LABEL_CLASS"
          class="flex min-w-0 flex-1 items-center gap-2 !whitespace-normal"
        >
          <Icon
            icon="i-lucide-message-circle"
            class="size-[0.9375rem] shrink-0 text-crm-menu-text dark:text-crm-menu-text-dark"
          />
          {{ t('PROACTIVE_ALERTS.WAIT') }}
        </span>
        <ComboBox
          :disabled="disabled"
          :model-value="settings.unanswered_minutes"
          :options="waitOptions"
          :aria-label="t('PROACTIVE_ALERTS.WAIT')"
          :trigger-class="CRM_FIELD_CLASS"
          class="w-32 shrink-0"
          chat-menu
          :show-search="false"
          :allow-deselect="false"
          @update:model-value="update('unanswered_minutes', $event)"
        />
      </div>
      <div
        v-if="isWhatsapp"
        class="flex min-h-12 flex-wrap items-center justify-between gap-3 py-2"
      >
        <span
          :class="CHAT_ACTION_MENU_LABEL_CLASS"
          class="flex min-w-0 flex-1 items-center gap-2 !whitespace-normal"
        >
          <Icon
            icon="i-lucide-hourglass"
            class="size-[0.9375rem] shrink-0 text-crm-menu-text dark:text-crm-menu-text-dark"
          />
          {{ t('PROACTIVE_ALERTS.WINDOW') }}
        </span>
        <ComboBox
          :disabled="disabled"
          :model-value="settings.whatsapp_window_minutes"
          :options="windowOptions"
          :aria-label="t('PROACTIVE_ALERTS.WINDOW')"
          :trigger-class="CRM_FIELD_CLASS"
          class="w-36 shrink-0"
          chat-menu
          :show-search="false"
          :allow-deselect="false"
          @update:model-value="update('whatsapp_window_minutes', $event)"
        />
      </div>
      <label class="flex min-h-12 items-center justify-between gap-4 py-2">
        <span
          :class="CHAT_ACTION_MENU_LABEL_CLASS"
          class="flex min-w-0 items-center gap-2 !whitespace-normal"
        >
          <Icon
            icon="i-lucide-user-round"
            class="size-[0.9375rem] shrink-0 text-crm-menu-text dark:text-crm-menu-text-dark"
          />
          {{ t('PROACTIVE_ALERTS.ESCALATE') }}
        </span>
        <Switch
          :disabled="disabled"
          :model-value="settings.escalate"
          :aria-label="t('PROACTIVE_ALERTS.ESCALATE')"
          @update:model-value="update('escalate', $event)"
        />
      </label>
      <p
        v-if="workingHoursEnabled"
        class="m-0 py-2 text-xs leading-4 text-crm-menu-text dark:text-crm-menu-text-dark"
      >
        {{ t('PROACTIVE_ALERTS.DEFERRED') }}
      </p>
    </div>
  </section>
</template>
