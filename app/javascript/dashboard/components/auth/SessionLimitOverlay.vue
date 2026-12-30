<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';

import AuthHeading from 'v3/components/Auth/AuthHeading.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  sessions: {
    type: Array,
    required: true,
  },
});

const emit = defineEmits(['revoke', 'revokeAll', 'cancel']);

const { t, locale } = useI18n();
const revokingId = ref(null);
const revokingAll = ref(false);

const sortedSessions = computed(() =>
  [...props.sessions].sort(
    (a, b) => new Date(b.created_at) - new Date(a.created_at)
  )
);

const formatDate = dateStr => {
  if (!dateStr) return '';
  return new Intl.DateTimeFormat(locale.value.replace('_', '-'), {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(new Date(dateStr));
};

const isUnknown = val => !val || val === 'Unknown' || val === 'Unknown Browser';

const sessionLabel = session => {
  const parts = [];
  if (!isUnknown(session.browser_name)) parts.push(session.browser_name);
  if (!isUnknown(session.platform_name)) parts.push(session.platform_name);
  return parts.join(' · ') || t('SESSION_LIMIT.UNKNOWN_DEVICE');
};

watch(
  () => props.sessions,
  () => {
    revokingId.value = null;
    revokingAll.value = false;
  }
);

const handleRevoke = session => {
  revokingId.value = session.id;
  emit('revoke', session.id);
};

const handleRevokeAll = () => {
  revokingAll.value = true;
  emit('revokeAll');
};
</script>

<template>
  <div class="w-full">
    <AuthHeading tag="h2" :title="$t('SESSION_LIMIT.TITLE')">
      {{ $t('SESSION_LIMIT.DESCRIPTION') }}
    </AuthHeading>

    <div
      v-overlay-scrollbar
      class="max-h-80 overflow-y-auto rounded-lg bg-ctl-raised p-1.5 shadow-ctl-raised"
    >
      <div
        v-for="session in sortedSessions"
        :key="session.id"
        class="flex items-center gap-2 rounded-md py-1.5 pe-1.5 ps-2.5"
      >
        <Icon
          icon="i-lucide-monitor"
          class="size-4 flex-shrink-0 text-n-ink-3"
        />
        <div class="min-w-0 flex-1">
          <p class="m-0 truncate text-ctl text-n-ink">
            {{ sessionLabel(session) }}
          </p>
          <p class="m-0 truncate text-xs text-n-ink-2">
            {{
              `${$t('SESSION_LIMIT.STARTED')} ${formatDate(session.created_at)}`
            }}
          </p>
        </div>
        <NextButton
          type="button"
          size="xs"
          intent="tertiary"
          :label="$t('SESSION_LIMIT.END')"
          :is-loading="revokingId === session.id"
          :disabled="revokingId !== null || revokingAll"
          @click="handleRevoke(session)"
        />
      </div>
    </div>

    <NextButton
      type="button"
      size="sm"
      intent="secondary"
      class="mt-3.5 w-full"
      :label="$t('SESSION_LIMIT.END_ALL')"
      :is-loading="revokingAll"
      :disabled="revokingId !== null"
      @click="handleRevokeAll"
    />
    <NextButton
      size="sm"
      slate
      link
      type="button"
      class="mt-5 hover:!no-underline"
      :label="$t('SESSION_LIMIT.CANCEL')"
      @click="() => emit('cancel')"
    />
  </div>
</template>
