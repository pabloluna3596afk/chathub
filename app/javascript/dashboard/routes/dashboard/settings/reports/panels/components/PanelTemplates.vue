<script setup>
import { computed, ref, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import {
  PANEL_TEMPLATE_KEYS,
  commercialAttributeOptions,
  attributeKey,
  attributeName,
} from '../panelTemplates';

const { t } = useI18n();
const router = useRouter();
const { accountScopedRoute } = useAccount();
const store = useStore();
const attributes = useMapGetter('attributes/getConversationAttributes');
const mapping = ref(false);
const stage = ref('');
const amount = ref('');
const failed = ref(false);
const loading = ref(true);
const options = computed(() =>
  commercialAttributeOptions(attributes.value || [])
);
const toOptions = values =>
  values.map(attr => ({
    value: attributeKey(attr),
    label: attributeName(attr),
  }));
const open = (template, query) =>
  router.push(
    accountScopedRoute('report_panels_template', { template }, query)
  );
const loadAttributes = async () => {
  failed.value = false;
  loading.value = true;
  try {
    await store.dispatch('attributes/get');
  } catch {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};
onMounted(loadAttributes);
</script>

<template>
  <section
    class="mb-6 grid gap-3"
    :aria-label="t('REPORT_PANELS.TEMPLATES.HEADING')"
  >
    <h2 class="text-lg font-medium text-n-slate-12">
      {{ t('REPORT_PANELS.TEMPLATES.HEADING') }}
    </h2>
    <p class="text-sm text-n-slate-11">
      {{ t('REPORT_PANELS.TEMPLATES.HINT') }}
    </p>
    <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
      <article
        v-for="key in PANEL_TEMPLATE_KEYS"
        :key="key"
        class="rounded-xl bg-n-alpha-1 p-4 flex flex-col gap-3 min-w-0"
      >
        <h3 class="text-sm font-medium text-n-slate-12">
          {{ t(`REPORT_PANELS.TEMPLATES.${key.toUpperCase()}.TITLE`) }}
        </h3>
        <p class="text-sm text-n-slate-11 flex-1">
          {{ t(`REPORT_PANELS.TEMPLATES.${key.toUpperCase()}.DESCRIPTION`) }}
        </p>
        <Button
          :label="
            t('REPORT_PANELS.TEMPLATES.VIEW', {
              name: t(`REPORT_PANELS.TEMPLATES.${key.toUpperCase()}.TITLE`),
            })
          "
          variant="faded"
          color="slate"
          size="sm"
          class="self-start max-w-full"
          @click="open(key)"
        />
      </article>
      <article class="rounded-xl bg-n-alpha-1 p-4 flex flex-col gap-3 min-w-0">
        <h3 class="text-sm font-medium text-n-slate-12">
          {{ t('REPORT_PANELS.TEMPLATES.COMMERCIAL.TITLE') }}
        </h3>
        <p class="text-sm text-n-slate-11 flex-1">
          {{ t('REPORT_PANELS.TEMPLATES.COMMERCIAL.DESCRIPTION') }}
        </p>
        <Button
          :label="t('REPORT_PANELS.TEMPLATES.COMMERCIAL.MAP')"
          variant="faded"
          color="slate"
          size="sm"
          class="self-start"
          :aria-expanded="mapping"
          @click="mapping = !mapping"
        />
      </article>
    </div>
    <div v-if="mapping" class="grid gap-3 rounded-xl border border-n-weak p-4">
      <p class="text-sm text-n-slate-11">
        {{ t('REPORT_PANELS.TEMPLATES.COMMERCIAL.MAPPING_HINT') }}
      </p>
      <p v-if="loading" role="status">{{ t('REPORT_PANELS.LOADING') }}</p>
      <div v-else-if="failed" role="alert" class="text-sm text-n-ruby-11">
        {{ t('REPORT_PANELS.ERRORS.LOAD') }}
        <Button
          :label="t('REPORT_PANELS.RETRY')"
          variant="ghost"
          size="sm"
          @click="loadAttributes"
        />
      </div>
      <template v-else>
        <p
          v-if="!options.stages.length || !options.amounts.length"
          class="text-sm text-n-slate-11"
        >
          {{ t('REPORT_PANELS.TEMPLATES.COMMERCIAL.MISSING') }}
        </p>
        <div class="grid gap-3 sm:grid-cols-2">
          <ComboBox
            v-model="stage"
            :options="toOptions(options.stages)"
            :aria-label="t('REPORT_PANELS.TEMPLATES.COMMERCIAL.STAGE')"
            :placeholder="t('REPORT_PANELS.TEMPLATES.COMMERCIAL.STAGE')"
          />
          <ComboBox
            v-model="amount"
            :options="toOptions(options.amounts)"
            :aria-label="t('REPORT_PANELS.TEMPLATES.COMMERCIAL.AMOUNT')"
            :placeholder="t('REPORT_PANELS.TEMPLATES.COMMERCIAL.AMOUNT')"
          />
        </div>
        <Button
          :label="t('REPORT_PANELS.TEMPLATES.COMMERCIAL.OPEN')"
          :disabled="!stage || !amount"
          size="sm"
          class="justify-self-start"
          @click="open('commercial', { stage, amount })"
        />
      </template>
    </div>
  </section>
</template>
