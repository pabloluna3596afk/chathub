<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';

const props = defineProps({
  title: { type: String, required: true },
  // null while loading; false when it could not be read.
  count: { type: [Number, Boolean], default: null },
  withUnit: { type: Boolean, default: false },
});

const { t } = useI18n();
const route = useRoute();

const text = computed(() =>
  props.withUnit
    ? t('LABEL_MGMT.USAGE.COUNT', { n: props.count }, props.count)
    : props.count
);
// Every status and every assignee: the list that opens holds what was counted.
const conversations = computed(() => ({
  name: 'label_conversations',
  params: { accountId: route.params.accountId, label: props.title },
  query: { status: 'all', assignee_type: 'all' },
}));
</script>

<template>
  <span
    v-if="count === null"
    class="block h-3 w-8 animate-pulse rounded bg-n-alpha-2"
    aria-hidden="true"
  />
  <span v-else-if="count === false" class="text-n-slate-10">{{ '—' }}</span>
  <span v-else-if="!count" class="text-n-slate-10">
    {{ t('LABEL_MGMT.USAGE.NONE') }}
  </span>
  <router-link
    v-else
    :to="conversations"
    class="rounded text-ctl tabular-nums !text-n-slate-12 !no-underline hover:!text-n-brand"
    :aria-label="t('LABEL_MGMT.USAGE.OPEN', { n: count, title }, count)"
  >
    {{ text }}
  </router-link>
</template>
