<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const { t } = useI18n();
const { isAdmin } = useAdmin();
const { currentAccount, accountId, updateAccount } = useAccount();
const store = useStore();
const cap = ref(50);
const saving = ref(false);
const error = ref('');
const valid = computed(
  () => Number.isInteger(cap.value) && cap.value >= 0 && cap.value <= 10000
);
const usage = computed(() => currentAccount.value?.captain_template_cap);
const changed = computed(() => !usage.value || cap.value !== usage.value.cap);
watch(
  usage,
  value => {
    if (value) cap.value = value.cap;
  },
  { immediate: true }
);
const refresh = async () => {
  const account = await store.dispatch('accounts/get', {
    accountId: accountId.value,
  });
  if (!account) throw new Error();
};
onMounted(async () => {
  try {
    await refresh();
  } catch {
    error.value = t('GENERAL_SETTINGS.FORM.CAPTAIN_TEMPLATE_CAP.ERROR');
  }
});
const save = async () => {
  if (!valid.value || !isAdmin.value || saving.value) return;
  saving.value = true;
  error.value = '';
  try {
    await updateAccount({ captain_template_daily_cap: cap.value });
    await refresh();
    useAlert(t('GENERAL_SETTINGS.FORM.CAPTAIN_TEMPLATE_CAP.SUCCESS'));
  } catch {
    error.value = t('GENERAL_SETTINGS.FORM.CAPTAIN_TEMPLATE_CAP.ERROR');
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <li
    v-if="isAdmin"
    class="flex flex-wrap items-center gap-x-4 gap-y-2 px-5 py-4"
    data-testid="support-template-cap"
  >
    <div class="min-w-0 flex-1 basis-64">
      <p class="m-0 text-body-main font-medium text-n-slate-12">
        {{ t('SUPPORT_TASKS.CAP_ROW') }}
      </p>
      <p class="m-0 text-body-small text-n-slate-11">
        {{ t('SUPPORT_TASKS.CAP_ROW_DESC') }}
      </p>
      <p
        v-if="!valid || error"
        role="alert"
        class="m-0 text-body-small text-n-ruby-11"
      >
        {{ error || t('GENERAL_SETTINGS.FORM.CAPTAIN_TEMPLATE_CAP.INVALID') }}
      </p>
    </div>
    <span v-if="usage" class="text-body-main tabular-nums text-n-slate-11">
      {{ t('GENERAL_SETTINGS.FORM.CAPTAIN_TEMPLATE_CAP.TODAY', usage) }}
    </span>
    <div class="flex items-center gap-2">
      <Input
        v-model.number="cap"
        type="number"
        min="0"
        max="10000"
        size="sm"
        class="w-24"
        :disabled="saving"
        :aria-label="t('GENERAL_SETTINGS.FORM.CAPTAIN_TEMPLATE_CAP.LABEL')"
        @keydown.enter="save"
      />
      <Button
        v-if="changed"
        sm
        intent="primary"
        :disabled="!valid || saving"
        :is-loading="saving"
        :label="t('SUPPORT_TASKS.SAVE')"
        @click="save"
      />
    </div>
  </li>
</template>
