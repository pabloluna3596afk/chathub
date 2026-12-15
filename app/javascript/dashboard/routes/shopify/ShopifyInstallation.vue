<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import {
  hasShopifyInstallation,
  clearShopifyInstallation,
  previewShopifyInstallation,
  completeShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

const { t } = useI18n();
const router = useRouter();
const user = useMapGetter('getCurrentUser');
const accounts = computed(() =>
  (user.value.accounts || []).filter(
    account => account.role === 'administrator' && account.status === 'active'
  )
);
const accountOptions = computed(() =>
  accounts.value.map(account => ({ value: account.id, label: account.name }))
);
const accountId = ref('');
const confirming = ref(false);
const { run, abort, isPending: loading } = useAbortableRequest();
const busy = computed(() => confirming.value || loading.value);
const preview = ref(null);
const reviewedBy = ref(null);
const error = ref('');
const done = ref(false);

watch(
  accounts,
  choices => {
    if (!choices.some(account => account.id === accountId.value)) {
      accountId.value = choices.length === 1 ? choices[0].id : '';
    }
  },
  { immediate: true }
);

const review = async () => {
  abort();
  error.value = '';
  preview.value = null;
  reviewedBy.value = null;
  const selectedAccountId = accountId.value;
  const userId = user.value.id;
  if (!selectedAccountId || !userId || !hasShopifyInstallation.value) return;
  try {
    const response = await run(signal =>
      previewShopifyInstallation(selectedAccountId, { signal })
    );
    if (!response) return;
    if (response.account.id !== selectedAccountId) throw new Error();
    preview.value = response;
    reviewedBy.value = userId;
  } catch {
    error.value = t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ERROR');
  }
};

watch([accountId, () => user.value.id], review, { immediate: true });

const confirm = async () => {
  if (
    !preview.value ||
    preview.value.account.id !== accountId.value ||
    reviewedBy.value !== user.value.id ||
    !accounts.value.some(account => account.id === accountId.value)
  )
    return;
  confirming.value = true;
  error.value = '';
  try {
    await completeShopifyInstallation(accountId.value);
    done.value = true;
  } catch {
    preview.value = null;
    error.value = t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ERROR');
  } finally {
    confirming.value = false;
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
    <p v-if="done" class="text-sm text-n-slate-11">
      {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.RETURN_TO_SHOPIFY') }}
    </p>
    <template v-else-if="!hasShopifyInstallation">
      <p>{{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.EXPIRED') }}</p>
    </template>
    <template v-else>
      <p class="text-sm text-n-slate-11">
        {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.HELP') }}
      </p>
      <template v-if="user.id">
        <p v-if="!accounts.length" class="text-sm">
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.NO_ACCOUNTS') }}
        </p>
        <ComboBox
          v-if="accounts.length > 1"
          id="shopify-link-account"
          v-model="accountId"
          :disabled="confirming"
          :options="accountOptions"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ACCOUNT')"
          :placeholder="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.SELECT')"
          :allow-deselect="false"
          teleport
        />
        <p v-if="loading" role="status" class="text-sm text-n-slate-11">
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CHECKING') }}
        </p>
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
      <Button
        v-if="error && accountId"
        intent="secondary"
        :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.RETRY')"
        :disabled="busy"
        @click="review"
      />
    </template>
    <Button
      v-if="done"
      intent="secondary"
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
