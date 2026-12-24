<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';

// One channel per row: the same list in onboarding and in inbox settings.
const props = defineProps({
  title: {
    type: String,
    required: true,
  },
  description: {
    type: String,
    default: '',
  },
  icon: {
    type: String,
    default: '',
  },
  // Inbox-shaped stub; when present the row shows the channel's brand icon.
  inbox: {
    type: Object,
    default: null,
  },
  actionLabel: {
    type: String,
    default: '',
  },
  isBeta: {
    type: Boolean,
    default: false,
  },
  disabled: {
    type: Boolean,
    default: false,
  },
});

const { t } = useI18n();

const action = computed(() => {
  if (props.actionLabel) return props.actionLabel;
  return props.disabled
    ? t('INBOX_MGMT.ADD.AUTH.UNAVAILABLE')
    : t('INBOX_MGMT.ADD.AUTH.CONNECT');
});
</script>

<template>
  <button
    type="button"
    :disabled="disabled"
    class="group flex min-h-8 w-full items-center gap-2 rounded-md px-2.5 py-1 text-start text-ctl text-crm-menu-text enabled:hover:bg-n-hover focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand disabled:cursor-not-allowed disabled:!opacity-100 dark:text-crm-menu-text-dark"
  >
    <span class="flex size-4 shrink-0" :class="{ 'opacity-50': disabled }">
      <ChannelIcon v-if="inbox" :inbox="inbox" use-brand-icon class="size-4" />
      <Icon v-else :icon="icon" class="size-4" />
    </span>
    <span
      class="flex min-w-0 flex-1 flex-col sm:flex-row sm:items-center sm:gap-3"
    >
      <span
        class="flex shrink-0 items-center gap-1.5"
        :class="[
          { 'sm:w-44': description },
          !disabled && 'text-crm-menu-strong dark:text-crm-menu-strong-dark',
        ]"
      >
        <span class="truncate">{{ title }}</span>
        <span
          v-if="isBeta"
          class="rounded bg-n-hover px-1 text-[0.625rem] leading-4"
        >
          {{ t('GENERAL.BETA') }}
        </span>
      </span>
      <span v-if="description" class="min-w-0 text-xs sm:truncate">
        {{ description }}
      </span>
    </span>
    <span
      class="shrink-0 text-xs"
      :class="{
        'group-hover:text-crm-menu-strong dark:group-hover:text-crm-menu-strong-dark':
          !disabled,
      }"
    >
      {{ action }}
    </span>
  </button>
</template>
