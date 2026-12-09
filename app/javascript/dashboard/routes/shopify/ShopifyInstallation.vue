<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import {
  hasShopifyInstallation,
  clearShopifyInstallation,
  previewShopifyInstallation,
  completeShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

const { t } = useI18n();
const store = useStore();
const router = useRouter();
const user = useMapGetter('getCurrentUser');
const accounts = computed(() =>
  (user.value.accounts || []).filter(
    account => account.role === 'administrator' && account.status === 'active'
  )
);
const accountId = ref('');
const busy = ref(false);
const preview = ref(null);
const reviewedBy = ref(null);
const error = ref('');
const done = ref(false);

const refreshLogin = async () => {
  busy.value = true;
  error.value = '';
  preview.value = null;
  accountId.value = '';
  try {
    await store.dispatch('setUser');
    if (!user.value.id)
      error.value = t('INTEGRATION_SETTINGS.SHOPIFY.LINK.LOGIN_REQUIRED');
  } catch {
    error.value = t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ERROR');
  } finally {
    busy.value = false;
  }
};

const review = async () => {
  busy.value = true;
  error.value = '';
  preview.value = null;
  try {
    const response = await previewShopifyInstallation(accountId.value);
    if (response.account.id !== accountId.value) throw new Error();
    preview.value = response;
    reviewedBy.value = user.value.id;
  } catch {
    error.value = t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ERROR');
  } finally {
    busy.value = false;
  }
};

const confirm = async () => {
  if (
    !preview.value ||
    reviewedBy.value !== user.value.id ||
    !accounts.value.some(account => account.id === accountId.value)
  )
    return;
  busy.value = true;
  error.value = '';
  try {
    await completeShopifyInstallation(accountId.value);
    done.value = true;
  } catch {
    preview.value = null;
    error.value = t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ERROR');
  } finally {
    busy.value = false;
  }
};

const cancel = () => {
  clearShopifyInstallation();
  router.replace('/app');
};
</script>

<template>
  <main
    class="mx-auto flex w-full max-w-xl flex-col gap-5 overflow-y-auto p-5 text-n-slate-12 md:p-8"
  >
    <h1 class="text-xl font-semibold">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.TITLE') }}
    </h1>
    <p v-if="done" role="status">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.SUCCESS') }}
    </p>
    <template v-else-if="!hasShopifyInstallation">
      <p>{{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.EXPIRED') }}</p>
    </template>
    <template v-else>
      <p class="text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.HELP') }}
      </p>
      <template v-if="!user.id">
        <a
          href="/app/login"
          target="_blank"
          rel="noopener noreferrer"
          class="min-h-11 py-3 text-n-blue-text underline"
          >{{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.LOGIN') }}</a
        >
        <p class="text-sm">
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.LOGIN_HELP') }}
        </p>
        <Button
          intent="secondary"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CONTINUE')"
          :disabled="busy"
          @click="refreshLogin"
        />
      </template>
      <template v-else>
        <p v-if="!accounts.length" class="text-sm">
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.NO_ACCOUNTS') }}
        </p>
        <label for="shopify-link-account" class="text-sm font-medium">{{
          t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ACCOUNT')
        }}</label>
        <select
          id="shopify-link-account"
          v-model="accountId"
          :disabled="busy"
          class="min-h-11 w-full rounded-lg border border-n-weak bg-n-solid-1 px-3 text-sm"
          @change="preview = null"
        >
          <option value="" disabled>
            {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.SELECT') }}
          </option>
          <option
            v-for="account in accounts"
            :key="account.id"
            :value="account.id"
          >
            {{ account.name }}
          </option>
        </select>
        <Button
          intent="secondary"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.REVIEW')"
          :disabled="busy || !accountId"
          @click="review"
        />
        <section
          v-if="preview"
          class="flex flex-col gap-3 rounded-lg border border-n-weak p-4"
        >
          <p class="break-words text-sm">
            {{
              t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CONFIRMATION', {
                shop: preview.shop,
                account: preview.account.name,
              })
            }}
          </p>
          <Button
            intent="primary"
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CONFIRM')"
            :disabled="busy"
            :is-loading="busy"
            @click="confirm"
          />
        </section>
      </template>
      <p v-if="error" role="alert" class="text-sm">{{ error }}</p>
    </template>
    <Button
      v-if="done"
      intent="primary"
      :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.SETTINGS')"
      @click="
        router.replace(
          `/app/accounts/${accountId}/settings/integrations/shopify`
        )
      "
    />
    <Button
      v-else
      intent="tertiary"
      :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CANCEL')"
      :disabled="busy"
      @click="cancel"
    />
  </main>
</template>
