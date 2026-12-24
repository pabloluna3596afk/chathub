<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Banner from 'dashboard/components-next/banner/Banner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import { META_RESTRICTION_STATUS_URL } from 'dashboard/constants/globals';
import metaTechProviderBlack from 'dashboard/assets/images/meta/meta_tech_provider_black.svg';
import metaTechProviderWhite from 'dashboard/assets/images/meta/meta_tech_provider_white.svg';
import PageHeader from '../../SettingsSubPageHeader.vue';

// What to have at hand before the Meta window opens, for WhatsApp, Instagram
// and Facebook. Each channel keeps its own connection flow.
const props = defineProps({
  channel: {
    type: String,
    required: true,
    validator: value => ['WHATSAPP', 'INSTAGRAM', 'FACEBOOK'].includes(value),
  },
  isLoading: { type: Boolean, default: false },
  isDisabled: { type: Boolean, default: false },
  // Warning shown while Meta restricts new connections.
  restrictionWarning: { type: String, default: '' },
});

const emit = defineEmits(['connect']);
const { t } = useI18n();

const metaTechProviderLive =
  window.chatwootConfig?.metaTechProviderLive === true;

const text = key => t(`INBOX_MGMT.ADD.META_CONNECT.${props.channel}.${key}`);

const requirements = computed(() =>
  ['FIRST', 'SECOND', 'THIRD'].map(key => ({
    key,
    title: text(`REQUIREMENTS.${key}.TITLE`),
    detail: text(`REQUIREMENTS.${key}.DETAIL`),
  }))
);
</script>

<template>
  <div class="w-full max-w-[40rem]">
    <PageHeader :header-title="text('TITLE')" :header-content="text('DESC')" />

    <section class="mt-5 rounded-lg bg-ctl-raised p-4 shadow-ctl-raised">
      <h3 class="text-[0.8125rem] font-medium leading-5 text-n-slate-12">
        {{ $t('INBOX_MGMT.ADD.META_CONNECT.REQUIREMENTS_TITLE') }}
      </h3>
      <ul class="m-0 mt-3 flex list-none flex-col gap-3 p-0">
        <li
          v-for="{ key, title, detail } in requirements"
          :key="key"
          class="flex items-start gap-2.5"
        >
          <Icon
            icon="i-lucide-check"
            class="mt-0.5 size-4 shrink-0 text-n-slate-11"
            aria-hidden="true"
          />
          <div class="min-w-0">
            <p class="mb-0 text-sm leading-5 text-n-slate-12">{{ title }}</p>
            <p
              class="mb-0 mt-0.5 text-[0.8125rem] leading-[1.125rem] text-n-slate-11"
            >
              {{ detail }}
            </p>
          </div>
        </li>
      </ul>
    </section>

    <Banner v-if="restrictionWarning" color="amber" class="mt-5 w-full">
      <div class="flex items-start gap-3 text-start">
        <Icon
          icon="i-lucide-triangle-alert"
          class="mt-0.5 size-4 flex-shrink-0"
        />
        <span>
          {{ restrictionWarning }}
          <a
            :href="META_RESTRICTION_STATUS_URL"
            class="link ui-link"
            rel="noopener noreferrer nofollow"
            target="_blank"
          >
            {{ $t('INBOX_MGMT.ADD.META_CONNECT.STATUS_LINK') }}
          </a>
        </span>
      </div>
    </Banner>

    <div class="mt-5 flex flex-wrap items-center gap-1">
      <NextButton
        size="sm"
        intent="primary"
        :disabled="isLoading || isDisabled"
        :is-loading="isLoading"
        :label="text('SUBMIT')"
        @click="emit('connect')"
      />
      <slot name="actions" />
    </div>

    <slot />

    <div
      v-if="metaTechProviderLive"
      class="mt-7 flex items-center gap-3"
      data-testid="meta-tech-provider"
    >
      <img
        :src="metaTechProviderBlack"
        alt="Meta Tech Provider"
        class="h-auto w-20 shrink-0 dark:hidden"
      />
      <img
        :src="metaTechProviderWhite"
        alt="Meta Tech Provider"
        class="hidden h-auto w-20 shrink-0 dark:block"
      />
      <p class="mb-0 text-[0.8125rem] leading-[1.125rem] text-n-slate-11">
        {{ text('BADGE') }}
      </p>
    </div>
  </div>
</template>
