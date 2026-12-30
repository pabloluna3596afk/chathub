<script setup>
import { useI18n } from 'vue-i18n';
import { useCalendarTime } from 'dashboard/composables/useCalendarTime';
import Icon from 'dashboard/components-next/icon/Icon.vue';
defineProps({ activities: { type: Array, required: true } });
const { t, locale } = useI18n();
const { timezone } = useCalendarTime();
const activityLabel = item => {
  const name = item.user?.name || t('SIDEBAR.CALENDAR_PAGE.MODAL.SYSTEM');
  return t(`SIDEBAR.CALENDAR_PAGE.MODAL.ACTIVITY.${item.action}`, { name });
};

const activityStamp = value => {
  if (!value) return '';
  return new Date(value).toLocaleString(locale.value, {
    timeZone: timezone.value,
    hourCycle: 'h23',
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
};

const activityChange = item => {
  if (item.details?.note) return item.details.note;
  const changes = [];
  const times = item.details?.start_at;
  if (Array.isArray(times) && times.length === 2) {
    changes.push(
      t('SIDEBAR.CALENDAR_PAGE.MODAL.TIME_CHANGED', {
        from: activityStamp(times[0]),
        to: activityStamp(times[1]),
      })
    );
  }
  const statuses = item.details?.appointment_status;
  if (Array.isArray(statuses)) {
    changes.push(
      t('SIDEBAR.CALENDAR_PAGE.MODAL.STATUS_CHANGED', {
        from: t(`SIDEBAR.CALENDAR_PAGE.STATUS.${statuses[0].toUpperCase()}`),
        to: t(`SIDEBAR.CALENDAR_PAGE.STATUS.${statuses[1].toUpperCase()}`),
      })
    );
  }
  return changes.join(' \u00b7 ');
};

const activityIcon = action =>
  ({
    created: 'i-lucide-plus',
    updated: 'i-lucide-pencil',
    deleted: 'i-lucide-trash-2',
    moved_in_google: 'i-lucide-calendar',
  })[action] || 'i-lucide-dot';

const activityColor = action =>
  ({
    created: 'bg-n-teal-3 text-n-teal-11',
    moved_in_google: 'bg-n-iris-3 text-n-iris-11',
    deleted: 'bg-n-ruby-3 text-n-ruby-11',
    updated: 'bg-n-slate-3 text-n-slate-11',
  })[action] || 'bg-n-slate-3 text-n-slate-11';
</script>

<template>
  <div class="min-h-32 pt-1">
    <p
      v-if="!activities.length"
      class="py-10 text-sm text-center text-n-slate-11"
    >
      {{ $t('SIDEBAR.CALENDAR_PAGE.MODAL.EMPTY_ACTIVITY') }}
    </p>
    <ol v-else class="flex flex-col list-none m-0 p-0">
      <li v-for="(item, index) in activities" :key="item.id" class="flex gap-3">
        <div class="flex flex-col items-center">
          <span
            class="flex size-6 shrink-0 items-center justify-center rounded-full"
            :class="activityColor(item.action)"
          >
            <Icon :icon="activityIcon(item.action)" class="size-3" />
          </span>
          <span
            v-if="index < activities.length - 1"
            class="w-px flex-1 bg-n-weak my-1"
          />
        </div>
        <div
          class="min-w-0 pb-5"
          :class="{ 'pb-0': index === activities.length - 1 }"
        >
          <p class="pt-1.5 text-sm font-medium text-n-slate-12">
            {{ activityLabel(item) }}
          </p>
          <p v-if="activityChange(item)" class="mt-0.5 text-xs text-n-slate-11">
            {{ activityChange(item) }}
          </p>
          <p class="mt-0.5 text-xs text-n-slate-10">
            {{ activityStamp(item.created_at) }}
          </p>
        </div>
      </li>
    </ol>
  </div>
</template>
