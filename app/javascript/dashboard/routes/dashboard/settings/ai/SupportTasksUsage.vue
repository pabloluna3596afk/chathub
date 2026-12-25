<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import Button from 'dashboard/components-next/button/Button.vue';
import { formatBillingDate } from '../billing/billingDate';
import { bagState } from './supportTasks';

const props = defineProps({
  limits: { type: Object, default: null },
  mode: { type: String, default: 'included' },
  periodEnd: { type: String, default: '' },
  loading: { type: Boolean, default: false },
  // What the rows already add up to, shown while the limits have not arrived.
  spentTotal: { type: Number, default: 0 },
});

const { t, locale } = useI18n();
const router = useRouter();
const { accountScopedRoute } = useAccount();
const numbers = computed(() => new Intl.NumberFormat(locale.value));
const state = computed(() =>
  bagState({ limits: props.limits, mode: props.mode })
);
const barColor = computed(
  () =>
    ({ ok: 'bg-n-blue-9', low: 'bg-n-amber-9', out: 'bg-n-ruby-9' })[
      state.value.kind
    ]
);
const renews = computed(() =>
  props.periodEnd
    ? t('SUPPORT_TASKS.RENEWS', {
        date: formatBillingDate(props.periodEnd, locale.value),
      })
    : ''
);
const goToBilling = () =>
  router.push(accountScopedRoute('billing_settings_index'));
</script>

<template>
  <section
    class="flex flex-wrap items-center gap-x-4 gap-y-2 rounded-xl border border-solid border-n-weak bg-n-solid-2 px-5 py-4"
    :aria-busy="loading"
    data-testid="support-usage"
  >
    <div
      v-if="loading"
      class="h-5 w-full animate-pulse rounded bg-n-slate-3"
      data-testid="support-usage-loading"
    />
    <template v-else>
      <p class="m-0 text-body-main font-medium text-n-slate-12">
        <template v-if="state.kind === 'unlimited'">
          {{ t('SUPPORT_TASKS.UNLIMITED') }}
        </template>
        <template v-else-if="state.kind === 'not_included'">
          {{ t('SUPPORT_TASKS.NOT_INCLUDED') }}
        </template>
        <template v-else-if="state.kind === 'used_only'">
          {{
            t('SUPPORT_TASKS.USED_ONLY', { used: numbers.format(state.used) })
          }}
        </template>
        <template
          v-else-if="
            state.kind === 'ok' || state.kind === 'low' || state.kind === 'out'
          "
        >
          {{
            t('SUPPORT_TASKS.USED_OF', {
              used: numbers.format(state.used),
              total: numbers.format(state.total),
            })
          }}
        </template>
        <template v-else-if="spentTotal > 0">
          {{
            t('SUPPORT_TASKS.USED_MONTH', { used: numbers.format(spentTotal) })
          }}
        </template>
      </p>
      <div
        v-if="['ok', 'low', 'out'].includes(state.kind)"
        class="h-2 min-w-24 flex-1 overflow-hidden rounded-full bg-n-slate-4"
        role="progressbar"
        aria-valuemin="0"
        aria-valuemax="100"
        :aria-valuenow="Math.round(state.percent)"
      >
        <div
          class="h-full rounded-full"
          :class="barColor"
          :style="{ width: `${state.percent}%` }"
        />
      </div>
      <span
        v-if="state.kind === 'low'"
        class="text-[13px] leading-[18px] font-medium text-n-amber-11"
        data-testid="support-usage-low"
      >
        {{ t('SUPPORT_TASKS.LOW') }}
      </span>
      <span
        v-if="state.kind === 'out'"
        class="text-[13px] leading-[18px] font-medium text-n-ruby-11"
        role="alert"
        data-testid="support-usage-out"
      >
        {{ t('SUPPORT_TASKS.OUT') }}
      </span>
      <Button
        v-if="['out', 'not_included'].includes(state.kind)"
        sm
        intent="secondary"
        :label="
          state.kind === 'out'
            ? t('SUPPORT_TASKS.BUY')
            : t('SUPPORT_TASKS.CHECK_PLAN')
        "
        @click="goToBilling"
      />
      <span
        v-if="renews && state.kind !== 'not_included'"
        class="text-[13px] leading-[18px] text-n-slate-11"
      >
        {{ renews }}
      </span>
    </template>
  </section>
</template>
