<script setup>
import { computed, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import PlansAPI from 'dashboard/api/plans';
import SectionLayout from './SectionLayout.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const { t } = useI18n();
const { currentAccount, accountId, updateAccount } = useAccount();
const { isAdmin } = useAdmin();
const plans = ref([]);
const saving = ref(false);
const error = ref('');
const eligible = computed(() =>
  plans.value.some(
    plan =>
      plan.id === currentAccount.value?.plan_id &&
      plan.feature_keys.includes('contact_owner')
  )
);
const form = reactive({});
const policies = ['normal', 'reserve', 'always'];
watch(
  [accountId, isAdmin],
  async ([id, admin], _, onCleanup) => {
    let active = true;
    onCleanup(() => {
      active = false;
    });
    plans.value = [];
    if (!admin) return;
    try {
      const { data } = await PlansAPI.get(id);
      if (active) plans.value = data;
    } catch {
      if (active) error.value = t('CONTACT_OWNER.ERROR');
    }
  },
  { immediate: true }
);
watch(
  currentAccount,
  account => {
    const settings = account?.settings || {};
    Object.assign(form, {
      contact_owner_enabled: settings.contact_owner_enabled ?? true,
      contact_owner_auto_set: settings.contact_owner_auto_set ?? true,
      contact_owner_offline_policy:
        settings.contact_owner_offline_policy ?? 'normal',
      contact_owner_reservation_minutes:
        settings.contact_owner_reservation_minutes ?? 5,
    });
    error.value = '';
  },
  { immediate: true }
);
const valid = computed(
  () =>
    !form.contact_owner_enabled ||
    form.contact_owner_offline_policy !== 'reserve' ||
    (Number.isInteger(form.contact_owner_reservation_minutes) &&
      form.contact_owner_reservation_minutes >= 1 &&
      form.contact_owner_reservation_minutes <= 1440)
);
const save = async () => {
  if (!valid.value || saving.value || !eligible.value || !isAdmin.value) return;
  saving.value = true;
  error.value = '';
  const id = accountId.value;
  try {
    const settings = { ...form };
    if (
      !form.contact_owner_enabled ||
      form.contact_owner_offline_policy !== 'reserve'
    ) {
      delete settings.contact_owner_reservation_minutes;
    }
    await updateAccount(settings);
    if (id === accountId.value) useAlert(t('CONTACT_OWNER.SUCCESS'));
  } catch {
    if (id === accountId.value) error.value = t('CONTACT_OWNER.ERROR');
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <SectionLayout
    v-if="isAdmin && eligible"
    with-border
    :title="t('CONTACT_OWNER.TITLE')"
    :description="t('CONTACT_OWNER.HELP')"
  >
    <form class="flex flex-col gap-4" @submit.prevent="save">
      <label
        class="flex items-center justify-between gap-3 text-sm text-n-slate-12"
      >
        {{ t('CONTACT_OWNER.ENABLED') }}
        <Switch
          v-model="form.contact_owner_enabled"
          :aria-label="t('CONTACT_OWNER.ENABLED')"
          :disabled="saving"
        />
      </label>
      <template v-if="form.contact_owner_enabled">
        <fieldset class="flex flex-col gap-3" :disabled="saving">
          <legend class="mb-3 text-sm font-medium text-n-slate-12">
            {{ t('CONTACT_OWNER.OFFLINE') }}
          </legend>
          <label
            v-for="policy in policies"
            :key="policy"
            class="flex items-start gap-2 text-sm text-n-slate-12 cursor-pointer"
          >
            <input
              v-model="form.contact_owner_offline_policy"
              type="radio"
              name="contact-owner-policy"
              :value="policy"
              class="mt-1 accent-n-brand"
            />
            {{ t(`CONTACT_OWNER.POLICIES.${policy}`) }}
          </label>
        </fieldset>
        <label
          v-if="form.contact_owner_offline_policy === 'reserve'"
          class="flex flex-col gap-2 text-sm text-n-slate-12"
        >
          {{ t('CONTACT_OWNER.MINUTES') }}
          <Input
            v-model.number="form.contact_owner_reservation_minutes"
            class="w-28"
            type="number"
            min="1"
            max="1440"
            step="1"
            :disabled="saving"
            :aria-label="t('CONTACT_OWNER.MINUTES')"
          />
          <span class="text-xs text-n-slate-11">{{
            t('CONTACT_OWNER.RESERVE_HELP')
          }}</span>
          <span v-if="!valid" role="alert" class="text-xs text-n-ruby-11">{{
            t('CONTACT_OWNER.INVALID')
          }}</span>
        </label>
        <div class="flex flex-col gap-2">
          <label
            class="flex items-center justify-between gap-3 text-sm text-n-slate-12"
          >
            {{ t('CONTACT_OWNER.AUTO_SET') }}
            <Switch
              v-model="form.contact_owner_auto_set"
              :aria-label="t('CONTACT_OWNER.AUTO_SET')"
              :disabled="saving"
            />
          </label>
          <p class="m-0 text-xs text-n-slate-11">
            {{ t('CONTACT_OWNER.AUTO_SET_HELP') }}
          </p>
        </div>
      </template>
      <p v-if="error" role="alert" class="m-0 text-sm text-n-ruby-11">
        {{ error }}
      </p>
      <Button
        class="self-start"
        intent="primary"
        type="submit"
        :label="t('CONTACT_OWNER.SAVE')"
        :disabled="!valid || saving"
        :is-loading="saving"
      />
    </form>
  </SectionLayout>
</template>
