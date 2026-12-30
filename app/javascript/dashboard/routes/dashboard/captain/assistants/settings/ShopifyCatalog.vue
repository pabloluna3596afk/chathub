<script setup>
import { computed, provide, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useAssistantSettings } from './useAssistantSettings';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { rememberShopifyCatalog } from 'dashboard/helper/shopifyCatalogReturn';
import CatalogAPI from 'dashboard/api/captain/shopifyCatalog';
import IntegrationsAPI from 'dashboard/api/integrations';
import SettingsPageLayout from 'dashboard/components-next/captain/pageComponents/assistant/settings/SettingsPageLayout.vue';
import SettingsToggleSection from 'dashboard/components-next/Settings/SettingsToggleSection.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import CatalogProduct from './ShopifyCatalogProduct.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { usePageSaveSection } from 'dashboard/composables/usePageSave';

provide('largeTouchTargets', true);

const { t, locale } = useI18n();
const route = useRoute();
const { assistantId } = useAssistantSettings();
const key = 'CAPTAIN.ASSISTANTS.SETTINGS.SHOPIFY_CATALOG';
const label = (name, params) => t(`${key}.${name}`, params);
const catalog = ref(null);
const draft = reactive({ enabled: false, source: 'live' });
const query = ref('');
const result = ref(null);
const error = ref('');
const searchError = ref('');
const saved = ref(false);
const settingsRequest = useAbortableRequest();
const searchRequest = useAbortableRequest();
const reconnectRequest = useAbortableRequest();
const dirty = computed(
  () =>
    catalog.value &&
    (draft.enabled !== catalog.value.enabled ||
      draft.source !== catalog.value.source)
);
const connected = computed(
  () =>
    catalog.value?.connected &&
    !catalog.value.reconnect_required &&
    !result.value?.reconnect_required
);
const syncBusy = computed(() =>
  ['queued', 'syncing'].includes(catalog.value?.sync_status)
);
const sourceOptions = computed(() =>
  ['live', 'synced'].map(value => ({
    value,
    label: label(value.toUpperCase()),
  }))
);
const partial = computed(
  () =>
    result.value &&
    (result.value.incomplete ||
      result.value.products_truncated ||
      result.value.products.some(product => product.variants_truncated))
);
const date = value =>
  value ? new Date(value).toLocaleString(locale.value) : label('NEVER');
const message = exception =>
  label(
    [401, 403].includes(exception.response?.status) ? 'NO_PERMISSION' : 'ERROR'
  );

const load = async () => {
  error.value = '';
  try {
    const response = await settingsRequest.run(signal =>
      CatalogAPI.getCatalog(assistantId.value, { signal })
    );
    if (!response) return;
    const preserveDraft = dirty.value;
    catalog.value = response.data;
    // A status refresh must preserve unsaved settings.
    if (!preserveDraft) {
      draft.enabled = response.data.enabled;
      draft.source = response.data.source;
    }
  } catch (exception) {
    error.value = message(exception);
  }
};
const save = async () => {
  error.value = '';
  saved.value = false;
  try {
    const response = await settingsRequest.run(signal =>
      CatalogAPI.updateCatalog(
        assistantId.value,
        { enabled: draft.enabled, source: draft.source },
        { signal }
      )
    );
    if (!response) return;
    catalog.value = response.data;
    draft.enabled = response.data.enabled;
    draft.source = response.data.source;
    result.value = null;
    saved.value = true;
  } catch (exception) {
    error.value = message(exception);
  }
};
const discard = () => {
  draft.enabled = catalog.value.enabled;
  draft.source = catalog.value.source;
  error.value = '';
};
const saveSection = async () => {
  await save();
  return !dirty.value;
};
const managed = usePageSaveSection({
  hasChanges: dirty,
  save: saveSection,
  discard,
  label: () => label('TITLE'),
});
const sync = async () => {
  error.value = '';
  try {
    const response = await settingsRequest.run(signal =>
      CatalogAPI.sync(assistantId.value, { signal })
    );
    if (response) catalog.value = response.data;
  } catch (exception) {
    error.value = message(exception);
  }
};
const search = async () => {
  if (!query.value.trim() || dirty.value || !connected.value) return;
  result.value = null;
  searchError.value = '';
  try {
    const response = await searchRequest.run(signal =>
      CatalogAPI.search(assistantId.value, query.value.trim(), { signal })
    );
    if (response) result.value = response.data;
  } catch (exception) {
    searchError.value = message(exception);
  }
};
const reconnect = async () => {
  error.value = '';
  try {
    const response = await reconnectRequest.run(() =>
      IntegrationsAPI.connectShopify({ shopDomain: catalog.value.shop_domain })
    );
    if (!response) return;
    rememberShopifyCatalog(route.params.accountId, assistantId.value);
    window.location.assign(response.data.redirect_url);
  } catch (exception) {
    error.value = message(exception);
  }
};
watch(
  () => [route.params.accountId, assistantId.value],
  () => {
    settingsRequest.abort();
    searchRequest.abort();
    reconnectRequest.abort();
    catalog.value = null;
    result.value = null;
    query.value = '';
    searchError.value = '';
    saved.value = false;
    load();
  },
  { immediate: true }
);
watch(query, () => {
  searchRequest.abort();
  result.value = null;
  searchError.value = '';
});
watch(draft, () => {
  saved.value = false;
  searchRequest.abort();
  result.value = null;
  searchError.value = '';
});
</script>

<template>
  <SettingsPageLayout
    :heading="label('TITLE')"
    :description="label('DESCRIPTION')"
  >
    <p v-if="error" role="alert" class="m-0 text-sm text-n-ruby-11">
      {{ error }}
    </p>
    <div v-if="!catalog" class="flex flex-col items-start gap-3">
      <p
        v-if="settingsRequest.isPending.value"
        role="status"
        class="text-body-main text-n-slate-11"
      >
        {{ label('LOADING') }}
      </p>
      <Button
        v-else
        intent="secondary"
        :label="label('REFRESH')"
        @click="load"
      />
    </div>
    <template v-else>
      <fieldset
        :disabled="
          settingsRequest.isPending.value || searchRequest.isPending.value
        "
        class="m-0 min-w-0 border-0 p-0"
      >
        <SettingsToggleSection
          v-model="draft.enabled"
          :header="label('ENABLE')"
          :description="label('ENABLE_HELP')"
          hide-toggle
        >
          <template #hiddenToggle>
            <span
              class="inline-flex h-4 w-7 shrink-0 items-center justify-center [@media(hover:none)]:size-11"
            >
              <Checkbox
                v-model="draft.enabled"
                :aria-label="label('ENABLE')"
                class="cursor-pointer disabled:cursor-not-allowed before:absolute before:inset-0 before:content-[''] [@media(hover:none)]:before:-inset-x-2 [@media(hover:none)]:before:-inset-y-3.5"
              />
            </span>
          </template>
          <div
            class="flex w-full flex-col gap-4 border-t border-n-weak px-4 pb-2 pt-4"
          >
            <ComboBox
              v-model="draft.source"
              :options="sourceOptions"
              :allow-deselect="false"
              :label="label('SOURCE')"
              :disabled="settingsRequest.isPending.value"
            />
            <p class="m-0 text-body-main text-n-slate-11">
              {{ label('SOURCE_HELP') }}
            </p>
            <p
              v-if="dirty"
              role="status"
              class="m-0 text-body-main text-n-slate-11"
            >
              {{ label('DIRTY') }}
            </p>
            <p
              v-if="saved"
              role="status"
              class="m-0 text-body-main text-n-slate-11"
            >
              {{ label('SAVED') }}
            </p>
          </div>
        </SettingsToggleSection>
      </fieldset>
      <section
        class="flex min-w-0 flex-col gap-3 rounded-xl border border-n-weak p-4"
      >
        <h3 class="m-0 text-heading-3 text-n-slate-12">
          {{ label('CONNECTION') }}
        </h3>
        <p class="m-0 break-words text-body-main text-n-slate-11">
          {{ catalog.connected ? catalog.shop_domain : label('DISCONNECTED') }}
        </p>
        <p
          v-if="catalog.reconnect_required || result?.reconnect_required"
          role="status"
          class="m-0 text-body-main text-n-amber-11"
        >
          {{ label('RECONNECT') }}
        </p>
        <Button
          v-if="catalog.reconnect_required || result?.reconnect_required"
          intent="secondary"
          :label="label('RECONNECT')"
          :disabled="reconnectRequest.isPending.value"
          @click="reconnect"
        />
        <RouterLink
          v-else-if="!catalog.connected"
          :to="{
            name: 'settings_integrations_shopify',
            params: { accountId: route.params.accountId },
          }"
          class="text-sm ui-link focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand [@media(hover:none)]:inline-flex [@media(hover:none)]:min-h-11 [@media(hover:none)]:min-w-11 [@media(hover:none)]:items-center"
        >
          {{ label('INTEGRATION') }}
        </RouterLink>
        <template v-if="catalog.source === 'synced'">
          <p role="status" class="m-0 text-body-main text-n-slate-11">
            {{ label(`STATUS.${catalog.sync_status}`) }}
          </p>
          <p class="m-0 text-body-main text-n-slate-11 tabular-nums">
            {{
              label('SNAPSHOT', {
                date: date(catalog.last_synced_at),
                count: catalog.product_count,
              })
            }}
          </p>
          <p
            v-if="catalog.sync_status === 'failed'"
            role="alert"
            class="m-0 text-body-main text-n-ruby-11"
          >
            {{
              label(
                catalog.error === 'catalog_ineligible'
                  ? 'INELIGIBLE'
                  : 'SYNC_ERROR'
              )
            }}
          </p>
          <p v-if="syncBusy" class="m-0 text-body-main text-n-slate-11">
            {{ label('SYNC_REFRESH') }}
          </p>
          <div class="flex flex-wrap gap-2">
            <Button
              v-if="connected"
              intent="secondary"
              :label="label('SYNC')"
              :disabled="dirty || syncBusy || settingsRequest.isPending.value"
              @click="sync"
            />
            <Button
              intent="tertiary"
              :label="label('REFRESH')"
              :disabled="settingsRequest.isPending.value"
              @click="load"
            />
          </div>
        </template>
      </section>
      <section class="flex min-w-0 flex-col gap-4">
        <h3 class="m-0 text-heading-3 text-n-slate-12">
          {{ label('SEARCH') }}
        </h3>
        <p class="m-0 text-body-main text-n-slate-11">
          {{ label('SEARCH_HELP') }}
        </p>
        <form class="flex flex-col items-start gap-3" @submit.prevent="search">
          <Input
            v-model="query"
            :label="label('QUERY')"
            :placeholder="label('PLACEHOLDER')"
            :maxlength="200"
            class="w-full"
            custom-input-class="[@media(hover:none)]:min-h-11"
            :disabled="dirty || !connected || settingsRequest.isPending.value"
          />
          <Button
            type="submit"
            intent="secondary"
            :label="label('SEARCH')"
            :disabled="
              !query.trim() ||
              dirty ||
              !connected ||
              settingsRequest.isPending.value ||
              searchRequest.isPending.value
            "
          />
        </form>
        <p
          v-if="searchRequest.isPending.value"
          role="status"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ label('SEARCHING') }}
        </p>
        <p
          v-if="searchError"
          role="alert"
          class="m-0 text-body-main text-n-ruby-11"
        >
          {{ searchError }}
        </p>
        <template v-if="result">
          <p role="status" class="m-0 text-body-main text-n-slate-11">
            {{
              label('RESULT_SOURCE', {
                source: label(`${result.source.toUpperCase()}_NAME`),
                date: date(result.updated_at),
              })
            }}
          </p>
          <p
            v-if="result.incomplete_reason === 'not_synced'"
            role="status"
            class="m-0 text-body-main text-n-slate-11"
          >
            {{ label('NOT_SYNCED') }}
          </p>
          <p
            v-if="partial"
            role="status"
            class="m-0 text-body-main text-n-amber-11"
          >
            {{ label('PARTIAL') }}
          </p>
          <p
            v-if="!result.products.length"
            role="status"
            class="m-0 text-body-main text-n-slate-11"
          >
            {{ label(partial ? 'INCOMPLETE_EMPTY' : 'EMPTY') }}
          </p>
          <CatalogProduct
            v-for="product in result.products"
            :key="product.id"
            :product="product"
          />
        </template>
      </section>
    </template>
    <SaveBar
      v-if="!managed"
      :has-changes="Boolean(dirty)"
      :saving="settingsRequest.isPending.value"
      :error="error"
      @save="saveSection"
      @discard="discard"
    />
  </SettingsPageLayout>
</template>
