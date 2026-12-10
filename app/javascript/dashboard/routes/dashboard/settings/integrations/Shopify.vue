<script setup>
import { ref, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import ShopifyNoticeSettings from './shopify/ShopifyNoticeSettings.vue';
import ShopifyNoticeConsent from './shopify/ShopifyNoticeConsent.vue';
import ShopifyNoticeTest from './shopify/ShopifyNoticeTest.vue';

defineProps({ error: { type: String, default: '' } });
const { t } = useI18n();
const loading = ref(true);
const failed = ref(false);
const data = ref(null);
const deliveries = ref([]);
const load = async () => {
  loading.value = true;
  failed.value = false;
  try {
    const response = await ShopifyNoticesAPI.get();
    data.value = response.data;
    if (data.value.connected) {
      const history = await ShopifyNoticesAPI.deliveries();
      deliveries.value = history.data;
    }
  } catch {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};
onMounted(load);
</script>

<template>
  <SettingsLayout :is-loading="loading">
    <template #header>
      <BaseSettingsHeader
        :title="t('INTEGRATION_SETTINGS.SHOPIFY.HEADER')"
        description=""
        feature-name="shopify_integration"
        :back-button-label="t('INTEGRATION_SETTINGS.HEADER')"
      />
    </template>
    <template #body>
      <div class="flex min-w-0 flex-col gap-6 pb-24 text-n-slate-12 md:pb-6">
        <div
          v-if="failed || error"
          role="alert"
          class="flex flex-col items-start gap-3"
        >
          <p>{{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.LOAD_ERROR') }}</p>
          <Button
            intent="secondary"
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.RETRY')"
            @click="load"
          />
        </div>
        <template v-if="data">
          <section
            class="flex flex-col items-start gap-3 rounded-lg border border-n-weak p-4"
          >
            <h2 class="text-base font-semibold">
              {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONNECTION') }}
            </h2>
            <p class="max-w-full break-words text-sm">
              {{
                data.connected
                  ? data.shop
                  : t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.DISCONNECTED')
              }}
            </p>
            <a
              v-if="!data.connected && data.public_install_url"
              :href="data.public_install_url"
              class="inline-flex min-h-11 items-center rounded-md bg-n-brand px-4 text-sm font-medium text-white focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-brand"
            >
              {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.INSTALL') }}
            </a>
            <p v-else-if="!data.connected" class="text-sm text-n-slate-11">
              {{
                t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.INSTALL_UNAVAILABLE')
              }}
            </p>
          </section>
          <template v-if="data.connected">
            <ShopifyNoticeSettings
              :config="data.config"
              :inboxes="data.inboxes"
              @saved="data.config = $event"
            />
            <ShopifyNoticeConsent />
            <ShopifyNoticeTest :config="data.config" />
          </template>
          <section v-if="data.connected" class="flex min-w-0 flex-col gap-3">
            <div class="flex flex-wrap items-center justify-between gap-2">
              <h2 class="text-base font-semibold">
                {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HISTORY') }}
              </h2>
              <Button
                intent="tertiary"
                :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.REFRESH')"
                @click="load"
              />
            </div>
            <p v-if="!deliveries.length" class="text-sm text-n-slate-11">
              {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EMPTY') }}
            </p>
            <ul
              v-else
              class="m-0 flex list-none flex-col divide-y divide-n-weak p-0"
            >
              <li
                v-for="delivery in deliveries"
                :key="delivery.id"
                class="flex flex-col gap-1 py-3 text-sm"
              >
                <span class="font-medium">{{
                  t(
                    `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EVENTS.${delivery.event}`
                  )
                }}</span>
                <span>{{
                  t(
                    `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.STATUSES.${delivery.status}`
                  )
                }}</span>
                <span v-if="delivery.reason" class="text-n-slate-11">{{
                  t(
                    `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.REASONS.${delivery.reason}`
                  )
                }}</span>
                <span v-if="delivery.message_status">{{
                  t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.MESSAGE_STATUS', {
                    status: t(
                      `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.MESSAGE_STATUSES.${delivery.message_status}`
                    ),
                  })
                }}</span>
                <time
                  :datetime="delivery.occurred_at"
                  class="text-n-slate-11"
                  >{{ new Date(delivery.occurred_at).toLocaleString() }}</time
                >
              </li>
            </ul>
          </section>
          <section v-if="data.exports.length" class="flex flex-col gap-3">
            <h2 class="text-base font-semibold">
              {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EXPORTS') }}
            </h2>
            <a
              v-for="item in data.exports"
              :key="item.id"
              :href="ShopifyNoticesAPI.exportUrl(item.id)"
              class="min-h-11 py-3 text-sm text-n-blue-text underline"
            >
              {{
                t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.DOWNLOAD', {
                  id: item.id,
                })
              }}
            </a>
          </section>
        </template>
      </div>
    </template>
  </SettingsLayout>
</template>
