<script setup>
import { ref, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { takeShopifyCatalogReturn } from 'dashboard/helper/shopifyCatalogReturn';
import { useStore } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Label from 'dashboard/components-next/label/Label.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import IntegrationsAPI from 'dashboard/api/integrations';
import ShopifyNoticesAPI from 'dashboard/api/integrations/shopifyNotices';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import ShopifyNoticeSettings from './shopify/ShopifyNoticeSettings.vue';
import ShopifyNoticeConsent from './shopify/ShopifyNoticeConsent.vue';
import ShopifyNoticeTest from './shopify/ShopifyNoticeTest.vue';

const props = defineProps({ error: { type: String, default: '' } });
const route = useRoute();
const router = useRouter();
const SHOPIFY_LOGO = '/dashboard/images/integrations/shopify.png';
const SHOPIFY_LOGO_DARK = '/dashboard/images/integrations/shopify-dark.png';
const { t } = useI18n();
const store = useStore();
const loading = ref(true);
const failed = ref(false);
const data = ref(null);
const deliveries = ref([]);
const disconnectDialog = ref(null);
const disconnecting = ref(false);
const disconnectError = ref('');
const load = async (showLoading = true) => {
  loading.value = showLoading;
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
const disconnect = async () => {
  disconnecting.value = true;
  disconnectError.value = '';
  try {
    await IntegrationsAPI.delete('shopify');
    store.commit('shopifyOrders/clear');
    await store.dispatch('integrations/get');
  } catch (error) {
    if (
      error.response?.status === 422 &&
      error.response?.data?.error ===
        'Shopify-billed integrations must be managed in Shopify'
    ) {
      disconnectError.value = 'DISCONNECT_BILLING_ERROR';
    } else {
      disconnectError.value = 'DISCONNECT_ERROR';
    }
    disconnecting.value = false;
    return;
  }

  disconnectDialog.value.close();
  data.value = {
    ...data.value,
    connected: false,
    config: {},
    inboxes: [],
    exports: [],
    public_install_url: data.value.public_install_url,
  };
  deliveries.value = [];
  disconnecting.value = false;
  await load(false);
};
onMounted(() => {
  const catalogRoute = takeShopifyCatalogReturn(route.params.accountId);
  if (catalogRoute && !props.error) {
    router.replace(catalogRoute);
    return;
  }
  load();
});
</script>

<template>
  <SettingsLayout
    :is-loading="loading"
    :loading-message="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="t('INTEGRATION_SETTINGS.SHOPIFY.HEADER')"
        description=""
        feature-name="shopify_integration"
        :back-button-label="t('INTEGRATION_SETTINGS.HEADER')"
      />
    </template>
    <template #body>
      <div
        class="flex min-w-0 max-w-6xl flex-col gap-4 pb-24 text-n-slate-12 md:pb-6"
      >
        <div
          v-if="failed || error"
          role="alert"
          class="flex flex-col items-start gap-3 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:p-6"
        >
          <p class="text-body-main text-n-ruby-11">
            {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.LOAD_ERROR') }}
          </p>
          <Button
            intent="secondary"
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.RETRY')"
            @click="load"
          />
        </div>
        <template v-if="data">
          <section
            class="flex min-w-0 flex-col gap-4 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:flex-row md:items-center md:p-6"
          >
            <div class="flex min-w-0 flex-1 items-center gap-4">
              <div
                class="flex size-12 shrink-0 items-center justify-center rounded-md border border-n-weak bg-n-alpha-3"
              >
                <img
                  :src="SHOPIFY_LOGO"
                  alt=""
                  width="32"
                  height="32"
                  class="size-8 dark:hidden"
                />
                <img
                  :src="SHOPIFY_LOGO_DARK"
                  alt=""
                  width="32"
                  height="32"
                  class="hidden size-8 dark:block"
                />
              </div>
              <div class="min-w-0">
                <h2 class="text-heading-3">
                  {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONNECTION') }}
                </h2>
                <p class="mt-1 break-words text-body-main text-n-slate-11">
                  {{
                    data.connected
                      ? data.shop
                      : t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.DISCONNECTED')
                  }}
                </p>
              </div>
            </div>
            <div
              v-if="data.connected"
              class="flex flex-wrap items-center gap-3"
            >
              <Label
                :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.CONNECTED')"
                color="teal"
                compact
              />
              <Button
                intent="destructive"
                class="min-h-11"
                :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.DISCONNECT')"
                @click="disconnectDialog.open()"
              />
            </div>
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
            <div
              class="grid min-w-0 grid-cols-1 items-start gap-4 xl:grid-cols-2"
            >
              <ShopifyNoticeConsent />
              <ShopifyNoticeTest :config="data.config" />
            </div>
          </template>
          <section
            v-if="data.connected"
            class="flex min-w-0 flex-col gap-4 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:p-6"
          >
            <div class="flex flex-wrap items-center justify-between gap-2">
              <h2 class="text-heading-3">
                {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HISTORY') }}
              </h2>
              <Button
                intent="tertiary"
                class="min-h-11"
                :label="t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.REFRESH')"
                @click="load"
              />
            </div>
            <p v-if="!deliveries.length" class="text-sm text-n-slate-11">
              {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EMPTY') }}
            </p>
            <table
              v-else
              class="block w-full table-fixed text-start text-body-main md:table"
            >
              <caption class="sr-only">
                {{
                  t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HISTORY')
                }}
              </caption>
              <thead class="hidden text-n-slate-11 md:table-header-group">
                <tr class="border-b border-n-weak">
                  <th
                    scope="col"
                    class="w-1/4 pb-3 pe-4 text-start font-medium"
                  >
                    {{
                      t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HISTORY_EVENT')
                    }}
                  </th>
                  <th scope="col" class="pb-3 pe-4 text-start font-medium">
                    {{
                      t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HISTORY_RESULT')
                    }}
                  </th>
                  <th scope="col" class="w-1/4 pb-3 text-start font-medium">
                    {{ t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.HISTORY_DATE') }}
                  </th>
                </tr>
              </thead>
              <tbody class="block md:table-row-group">
                <tr
                  v-for="delivery in deliveries"
                  :key="delivery.id"
                  class="mb-3 block rounded-lg border border-n-weak p-4 last:mb-0 md:mb-0 md:table-row md:rounded-none md:border-0 md:border-b md:p-0 md:last:border-b-0"
                >
                  <th
                    scope="row"
                    class="block text-start font-medium md:table-cell md:py-3 md:pe-4 md:align-top"
                  >
                    {{
                      t(
                        `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.EVENTS.${delivery.event}`
                      )
                    }}
                  </th>
                  <td
                    class="block py-2 md:table-cell md:py-3 md:pe-4 md:align-top"
                  >
                    <span class="block">{{
                      t(
                        `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.STATUSES.${delivery.status}`
                      )
                    }}</span>
                    <span
                      v-if="delivery.reason"
                      class="mt-1 block break-words text-n-slate-11"
                      >{{
                        t(
                          `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.REASONS.${delivery.reason}`
                        )
                      }}</span
                    >
                    <span
                      v-if="delivery.message_status"
                      class="mt-1 block text-n-slate-11"
                      >{{
                        t(
                          'INTEGRATION_SETTINGS.SHOPIFY.NOTICES.MESSAGE_STATUS',
                          {
                            status: t(
                              `INTEGRATION_SETTINGS.SHOPIFY.NOTICES.MESSAGE_STATUSES.${delivery.message_status}`
                            ),
                          }
                        )
                      }}</span
                    >
                  </td>
                  <td class="block md:table-cell md:py-3 md:align-top">
                    <time
                      :datetime="delivery.occurred_at"
                      class="text-n-slate-11"
                      >{{
                        new Date(delivery.occurred_at).toLocaleString()
                      }}</time
                    >
                  </td>
                </tr>
              </tbody>
            </table>
          </section>
          <section
            v-if="data.exports.length"
            class="flex flex-col gap-3 rounded-xl bg-n-card p-4 outline outline-1 outline-n-container md:p-6"
          >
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
    <Dialog
      ref="disconnectDialog"
      type="alert"
      :title="t('INTEGRATION_SETTINGS.SHOPIFY.DELETE.TITLE')"
      :description="t('INTEGRATION_SETTINGS.SHOPIFY.DELETE.MESSAGE')"
      :confirm-button-label="
        t('INTEGRATION_SETTINGS.SHOPIFY.NOTICES.DISCONNECT')
      "
      :cancel-button-label="t('INTEGRATION_SETTINGS.SHOPIFY.STORE_URL.CANCEL')"
      :is-loading="disconnecting"
      :disable-confirm-button="disconnecting"
      @confirm="disconnect"
    >
      <p
        v-if="disconnectError"
        role="alert"
        class="text-body-main text-n-ruby-11"
      >
        {{ t(`INTEGRATION_SETTINGS.SHOPIFY.NOTICES.${disconnectError}`) }}
      </p>
    </Dialog>
  </SettingsLayout>
</template>
