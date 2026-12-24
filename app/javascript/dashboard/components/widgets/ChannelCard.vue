<script setup>
import Icon from 'next/icon/Icon.vue';
import ChannelIcon from 'next/icon/ChannelIcon.vue';

defineProps({
  title: { type: String, required: true },
  description: { type: String, default: '' },
  icon: { type: String, default: '' },
  // Inbox-shaped stub; when present the card shows the channel's brand icon.
  inbox: { type: Object, default: null },
  isBeta: { type: Boolean, default: false },
});
</script>

<template>
  <button
    type="button"
    class="flex w-full items-center gap-3 rounded-lg bg-ctl-raised p-4 text-start shadow-ctl-raised transition-colors hover:bg-ctl-raised-hover focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand motion-reduce:transition-none sm:flex-col sm:items-start sm:gap-2.5"
  >
    <ChannelIcon
      v-if="inbox"
      :inbox="inbox"
      use-brand-icon
      class="size-[1.625rem] shrink-0 text-n-slate-12"
    />
    <Icon
      v-else
      :icon="icon"
      class="size-[1.625rem] shrink-0 text-n-slate-12"
    />
    <span class="flex min-w-0 flex-col gap-0.5">
      <span
        class="flex items-center gap-1.5 text-sm font-medium leading-5 text-n-slate-12"
      >
        {{ title }}
        <span
          v-if="isBeta"
          class="rounded bg-n-hover px-1 text-[0.625rem] font-normal leading-4 text-n-slate-11"
        >
          {{ $t('GENERAL.BETA') }}
        </span>
      </span>
      <span class="text-[0.8125rem] leading-[1.125rem] text-n-slate-11">
        {{ description }}
      </span>
    </span>
  </button>
</template>
