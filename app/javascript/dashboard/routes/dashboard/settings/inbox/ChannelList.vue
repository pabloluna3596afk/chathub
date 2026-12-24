<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useChannelAvailability } from 'dashboard/composables/useChannelAvailability';
import { CHANNEL_LIST } from 'dashboard/routes/dashboard/onboarding/inbox-setup/constants';

import ChannelCard from 'dashboard/components/widgets/ChannelCard.vue';
import Icon from 'next/icon/Icon.vue';
import PageHeader from '../SettingsSubPageHeader.vue';

const MAIN_CHANNELS = [
  'whatsapp',
  'instagram',
  'facebook',
  'website',
  'email',
  'telegram',
];
const MORE_CHANNELS = [
  'tiktok',
  'sms',
  'line',
  'voice',
  'whatsapp_call',
  'api',
];
const MORE_ID = 'more-inbox-channels';

const { t, locale } = useI18n();
const router = useRouter();
const { accountId } = useAccount();
const { isLoading, isActive, canRequestAccess, isBeta } =
  useChannelAvailability();
const globalConfig = useMapGetter('globalConfig/get');

const isMoreOpen = ref(false);

const customName = key =>
  key === 'api' ? globalConfig.value.apiChannelName : '';

const buildChannel = key => {
  const text = `INBOX_MGMT.ADD.AUTH.PICKER.${key.toUpperCase()}`;
  const type = key === 'whatsapp_call' ? 'whatsapp' : key;
  const { inbox, fallbackIcon } = CHANNEL_LIST.find(
    channel => channel.type === type
  );

  return {
    key,
    title: customName(key) || t(`${text}.TITLE`),
    description: canRequestAccess(key)
      ? t('INBOX_MGMT.ADD.AUTH.CHANNEL.TIKTOK.ACCESS_REQUEST_DESCRIPTION')
      : t(`${text}.DESCRIPTION`),
    icon: fallbackIcon,
    inbox,
    isBeta: isBeta(key),
  };
};

const availableChannels = keys =>
  keys.filter(key => isActive(key) || canRequestAccess(key)).map(buildChannel);

const mainChannels = computed(() => availableChannels(MAIN_CHANNELS));
const moreChannels = computed(() => availableChannels(MORE_CHANNELS));

const moreSummary = computed(() =>
  new Intl.ListFormat(locale.value.replace('_', '-'), {
    type: 'conjunction',
  }).format(
    moreChannels.value.map(
      ({ key }) =>
        customName(key) ||
        t(`INBOX_MGMT.ADD.AUTH.PICKER.${key.toUpperCase()}.SHORT_NAME`)
    )
  )
);

const hint = computed(() => {
  if (isLoading.value) return '';
  return mainChannels.value.length || moreChannels.value.length
    ? t('INBOX_MGMT.ADD.AUTH.HINT')
    : t('INBOX_MGMT.ADD.AUTH.PICKER.EMPTY');
});

const openChannel = key => {
  if (canRequestAccess(key)) {
    window.$chatwoot?.toggle();
    return;
  }
  router.push({
    name: 'settings_inboxes_page_channel',
    params: { sub_page: key, accountId: accountId.value },
  });
};
</script>

<template>
  <div>
    <PageHeader
      :header-title="$t('INBOX_MGMT.ADD.AUTH.QUESTION')"
      :header-content="hint"
    />
    <woot-loading-state v-if="isLoading" />
    <template v-else>
      <div
        v-if="mainChannels.length"
        class="mb-4 grid auto-rows-fr gap-3 sm:grid-cols-2 lg:grid-cols-3"
      >
        <ChannelCard
          v-for="{
            key,
            title,
            description,
            icon,
            inbox,
            isBeta: beta,
          } in mainChannels"
          :key="key"
          :title="title"
          :description="description"
          :icon="icon"
          :inbox="inbox"
          :is-beta="beta"
          @click="openChannel(key)"
        />
      </div>
      <template v-if="moreChannels.length">
        <div
          class="flex flex-wrap items-center gap-x-2.5 gap-y-1 text-[0.8125rem] leading-[1.125rem]"
        >
          <button
            type="button"
            class="flex min-h-6 items-center gap-1.5 rounded p-0 font-medium text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand"
            :aria-expanded="isMoreOpen"
            :aria-controls="MORE_ID"
            @click="isMoreOpen = !isMoreOpen"
          >
            {{ $t('INBOX_MGMT.ADD.AUTH.PICKER.MORE') }}
            <Icon
              icon="i-lucide-chevron-down"
              class="size-3.5 text-n-slate-11 transition-transform duration-150 motion-reduce:transition-none"
              :class="{ 'rotate-180': isMoreOpen }"
            />
          </button>
          <span class="text-n-slate-11">{{ moreSummary }}</span>
        </div>
        <Transition
          enter-active-class="transition duration-150 ease-out motion-reduce:transition-none"
          enter-from-class="-translate-y-1 opacity-0"
          leave-active-class="transition duration-100 ease-in motion-reduce:transition-none"
          leave-to-class="-translate-y-1 opacity-0"
        >
          <div
            v-show="isMoreOpen"
            :id="MORE_ID"
            class="mt-3 grid auto-rows-fr gap-3 sm:grid-cols-2 lg:grid-cols-3"
          >
            <ChannelCard
              v-for="{
                key,
                title,
                description,
                icon,
                inbox,
                isBeta: beta,
              } in moreChannels"
              :key="key"
              :title="title"
              :description="description"
              :icon="icon"
              :inbox="inbox"
              :is-beta="beta"
              @click="openChannel(key)"
            />
          </div>
        </Transition>
      </template>
    </template>
  </div>
</template>
