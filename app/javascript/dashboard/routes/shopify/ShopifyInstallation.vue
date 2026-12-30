<script setup>
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useUISettings } from 'dashboard/composables/useUISettings';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import StepProgress from 'dashboard/components/ui/StepProgress.vue';
import {
  hasShopifyInstallation,
  pendingShopifyLocale,
  clearShopifyInstallation,
  previewShopifyInstallation,
  completeShopifyInstallation,
} from 'dashboard/composables/useShopifyInstallation';

const SHOPIFY_LOGO = '/dashboard/images/integrations/shopify.png';
const SHOPIFY_LOGO_DARK = '/dashboard/images/integrations/shopify-dark.png';
const CHATHUB_LOGO = '/brand-assets/logo_thumbnail.svg';
const CHATHUB_LOGO_DARK = '/brand-assets/logo_thumbnail_dark.svg';

const { t, locale } = useI18n();
const router = useRouter();
const user = useMapGetter('getCurrentUser');
const { uiSettings } = useUISettings();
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
const errorCode = ref('');
const failedConnecting = ref(false);
const done = ref(false);
const connectedShop = ref('');
const connectedAccount = ref('');
// Built by the server from the verified store; never from this browser.
const returnUrl = ref('');

// Errors that trying again cannot fix: the person has to do something else.
const FINAL_ERRORS = [
  'expired',
  'shop_in_use',
  'replace_blocked_billing',
  'admin_required',
  'other_administrator',
  'other_account',
  'feature_disabled',
  'account_suspended',
  'scopes_missing',
  'unavailable',
];
const KNOWN_ERRORS = [...FINAL_ERRORS, 'session', 'replace_required'];
const failWith = e => {
  const code = e?.response?.data?.code;
  errorCode.value = KNOWN_ERRORS.includes(code) ? code : '';
  // Verified by the server from the permission this person holds.
  if (!returnUrl.value && e?.response?.data?.return_url) {
    returnUrl.value = e.response.data.return_url;
  }
  error.value = errorCode.value
    ? t(
        `INTEGRATION_SETTINGS.SHOPIFY.LINK.ERRORS.${errorCode.value.toUpperCase()}`
      )
    : t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ERROR');
};
const canRetry = computed(() => !FINAL_ERRORS.includes(errorCode.value));
const replaces = computed(() => preview.value?.replaces || '');

// Language (R10): the person's own, else the chosen account's, else Shopify's.
const initialLocale = locale.value;
const wantedLocale = computed(() => {
  const own = uiSettings.value?.locale;
  if (own) return own;
  const chosen = (user.value.accounts || []).find(
    account => account.id === accountId.value
  );
  return chosen?.locale || pendingShopifyLocale.value || '';
});
watch(
  wantedLocale,
  wanted => {
    if (wanted && wanted !== locale.value) locale.value = wanted;
  },
  { immediate: true }
);
// The rest of the panel keeps deciding its own language.
onBeforeUnmount(() => {
  locale.value = initialLocale;
});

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
  errorCode.value = '';
  failedConnecting.value = false;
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
    returnUrl.value = response.return_url || '';
  } catch (e) {
    failWith(e);
  }
};

watch([accountId, () => user.value.id], review, { immediate: true });

const confirm = async () => {
  if (
    confirming.value ||
    !preview.value ||
    preview.value.account.id !== accountId.value ||
    reviewedBy.value !== user.value.id ||
    !accounts.value.some(account => account.id === accountId.value)
  )
    return;
  confirming.value = true;
  error.value = '';
  errorCode.value = '';
  failedConnecting.value = false;
  const { shop } = preview.value;
  const accountName = preview.value.account.name;
  try {
    const data = await completeShopifyInstallation(accountId.value, {
      replace: Boolean(replaces.value),
    });
    connectedShop.value = data?.shop || shop;
    connectedAccount.value = accountName;
    returnUrl.value = data?.return_url || returnUrl.value;
    done.value = true;
  } catch (e) {
    preview.value = null;
    failedConnecting.value = true;
    failWith(e);
  } finally {
    confirming.value = false;
  }
};

// After connecting, the person goes back to the app in Shopify by themselves.
const RETURN_DELAY = 2000;
const returning = ref(false);
let returnTimer;
const stopReturnTimer = () => {
  clearTimeout(returnTimer);
  returnTimer = undefined;
  returning.value = false;
};
const backToShopify = () => {
  stopReturnTimer();
  if (returnUrl.value) window.location.assign(returnUrl.value);
};
watch(done, isDone => {
  if (!isDone || !returnUrl.value) return;
  returning.value = true;
  returnTimer = setTimeout(backToShopify, RETURN_DELAY);
});
// Coming back with the browser's back button restores this page from memory:
// it must not jump again.
const onPageShow = event => {
  if (event.persisted) stopReturnTimer();
};
onMounted(() => window.addEventListener('pageshow', onPageShow));
onBeforeUnmount(() => {
  stopReturnTimer();
  window.removeEventListener('pageshow', onPageShow);
});

// The permission is deleted before leaving.
const cancel = () => {
  clearShopifyInstallation();
  if (returnUrl.value) window.location.assign(returnUrl.value);
  else router.replace('/app');
};
const unfixableError = computed(() => Boolean(error.value) && !canRetry.value);

// All three steps are done once the store is connected (current = 4).
const currentStep = computed(() => {
  if (done.value) return 4;
  if (confirming.value || failedConnecting.value) return 3;
  return preview.value ? 2 : 1;
});
const steps = computed(() => [
  t('INTEGRATION_SETTINGS.SHOPIFY.LINK.STEPS.ACCOUNT'),
  t('INTEGRATION_SETTINGS.SHOPIFY.LINK.STEPS.REVIEW'),
  t('INTEGRATION_SETTINGS.SHOPIFY.LINK.STEPS.CONNECT'),
]);

const showPair = computed(() => done.value || Boolean(preview.value));
const pairShop = computed(() =>
  done.value ? connectedShop.value : preview.value?.shop
);
const pairAccount = computed(() =>
  done.value ? connectedAccount.value : preview.value?.account.name
);
const shopName = computed(() =>
  (pairShop.value || '').replace(/\.myshopify\.(com|io)$/, '')
);
const helpText = computed(() => {
  if (done.value || confirming.value) return '';
  if (preview.value) return t('INTEGRATION_SETTINGS.SHOPIFY.LINK.REVIEW_HELP');
  return accounts.value.length > 1
    ? t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CHOOSE_HELP')
    : '';
});
const connectLabel = computed(() => {
  if (confirming.value)
    return t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CONNECTING');
  return t(
    replaces.value
      ? 'INTEGRATION_SETTINGS.SHOPIFY.LINK.CONFIRM_REPLACE'
      : 'INTEGRATION_SETTINGS.SHOPIFY.LINK.CONFIRM'
  );
});
</script>

<template>
  <main
    v-overlay-scrollbar
    class="mx-auto flex w-full max-w-xl flex-col gap-5 overflow-y-auto p-5 text-n-slate-12 md:p-8"
  >
    <h1 class="m-0 text-xl font-semibold" :role="done ? 'status' : undefined">
      {{
        done
          ? t('INTEGRATION_SETTINGS.SHOPIFY.LINK.SUCCESS', {
              account: connectedAccount,
            })
          : t('INTEGRATION_SETTINGS.SHOPIFY.LINK.TITLE')
      }}
    </h1>

    <template v-if="!hasShopifyInstallation && !done">
      <p class="m-0">{{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.EXPIRED') }}</p>
      <div>
        <Button
          intent="secondary"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.GO_TO_CHATHUB')"
          @click="router.replace('/app')"
        />
      </div>
    </template>

    <template v-else>
      <StepProgress
        :steps="steps"
        :current="currentStep"
        :aria-label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ARIA')"
      />
      <p v-if="helpText" class="m-0 text-sm text-n-slate-11">
        {{ helpText }}
      </p>

      <template v-if="user.id && !done">
        <p v-if="!accounts.length" class="m-0 text-sm">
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
        <p
          v-if="loading"
          role="status"
          class="m-0 flex items-center gap-2 text-sm text-n-slate-11"
        >
          <Icon
            icon="i-lucide-loader-circle"
            class="size-4 motion-safe:animate-spin"
          />
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CHECKING') }}
        </p>
      </template>

      <section
        v-if="showPair"
        data-testid="shopify-pair"
        class="flex flex-col gap-3 rounded-lg border border-n-weak p-4"
      >
        <div
          class="flex flex-col items-stretch gap-3 sm:flex-row sm:items-center"
        >
          <div class="flex min-w-0 flex-1 items-center gap-3">
            <span
              class="flex size-10 shrink-0 items-center justify-center rounded-md border border-n-weak bg-n-alpha-3"
            >
              <img
                :src="SHOPIFY_LOGO"
                alt=""
                class="size-6 dark:hidden"
                width="24"
                height="24"
              />
              <img
                :src="SHOPIFY_LOGO_DARK"
                alt=""
                class="hidden size-6 dark:block"
                width="24"
                height="24"
              />
            </span>
            <div class="min-w-0">
              <p
                data-testid="pair-shop"
                class="m-0 truncate text-sm font-medium"
                :title="pairShop"
              >
                {{ shopName }}
              </p>
              <p
                data-testid="pair-domain"
                class="m-0 truncate text-xs text-n-slate-11"
                :title="pairShop"
              >
                {{ pairShop }}
              </p>
            </div>
          </div>
          <Icon
            icon="i-lucide-link-2"
            class="size-4 shrink-0 self-center text-n-slate-10 max-sm:rotate-90"
          />
          <div class="flex min-w-0 flex-1 items-center gap-3">
            <span
              class="flex size-10 shrink-0 items-center justify-center rounded-md border border-n-weak bg-n-alpha-3"
            >
              <img
                :src="CHATHUB_LOGO"
                alt=""
                class="size-6 dark:hidden"
                width="24"
                height="24"
              />
              <img
                :src="CHATHUB_LOGO_DARK"
                alt=""
                class="hidden size-6 dark:block"
                width="24"
                height="24"
              />
            </span>
            <div class="min-w-0">
              <p
                data-testid="pair-account"
                class="m-0 truncate text-sm font-medium"
                :title="pairAccount"
              >
                {{ pairAccount }}
              </p>
              <p class="m-0 truncate text-xs text-n-slate-11">
                {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.ACCOUNT') }}
              </p>
            </div>
          </div>
        </div>
        <template v-if="!done">
          <p v-if="replaces" class="m-0 break-words text-sm font-medium">
            {{
              t('INTEGRATION_SETTINGS.SHOPIFY.LINK.REPLACE', {
                old: replaces,
                shop: pairShop,
              })
            }}
          </p>
          <p class="m-0 text-sm text-n-slate-11">
            {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.NOTE') }}
          </p>
          <div class="flex flex-wrap gap-2">
            <Button
              intent="primary"
              :label="connectLabel"
              :disabled="busy"
              :is-loading="confirming"
              @click="confirm"
            />
            <Button
              v-if="!confirming"
              intent="secondary"
              :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CANCEL')"
              :disabled="busy"
              @click="cancel"
            />
          </div>
        </template>
      </section>

      <p v-if="error" role="alert" class="m-0 text-sm text-n-ruby-11">
        {{ error }}
      </p>
      <div
        v-if="error && ((accountId && canRetry) || returnUrl)"
        class="flex flex-wrap gap-2"
      >
        <Button
          v-if="accountId && canRetry"
          intent="secondary"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.RETRY')"
          :disabled="busy"
          @click="review"
        />
        <Button
          v-if="returnUrl"
          :intent="unfixableError ? 'primary' : 'secondary'"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.BACK_TO_SHOPIFY')"
          :disabled="busy"
          @click="backToShopify"
        />
      </div>

      <template v-if="done">
        <p
          v-if="returning"
          role="status"
          data-testid="returning"
          class="m-0 flex items-center gap-2 text-sm text-n-slate-11"
        >
          <Icon
            icon="i-lucide-loader-circle"
            class="size-4 motion-safe:animate-spin"
          />
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.RETURNING') }}
        </p>
        <p
          v-else-if="!returnUrl"
          role="status"
          class="m-0 text-sm text-n-slate-11"
        >
          {{ t('INTEGRATION_SETTINGS.SHOPIFY.LINK.RETURN_TO_SHOPIFY') }}
        </p>
        <div class="flex flex-wrap gap-2">
          <Button
            v-if="returnUrl"
            intent="primary"
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.BACK_TO_SHOPIFY')"
            @click="backToShopify"
          />
          <Button
            v-else
            intent="primary"
            :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.SETTINGS')"
            @click="
              router.replace(
                `/app/accounts/${accountId}/settings/integrations/shopify`
              )
            "
          />
        </div>
      </template>
      <div
        v-else-if="!preview && !confirming && !(unfixableError && returnUrl)"
      >
        <Button
          intent="secondary"
          :label="t('INTEGRATION_SETTINGS.SHOPIFY.LINK.CANCEL')"
          :disabled="busy"
          @click="cancel"
        />
      </div>
    </template>
  </main>
</template>
