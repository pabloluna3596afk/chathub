<script setup>
import { computed, ref, watch } from 'vue';
import camelcaseKeys from 'camelcase-keys';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useContactName } from 'dashboard/composables/useContactName';
import { hasUsableContactName } from 'shared/helpers/contactName';
import ContactAPI from 'dashboard/api/contacts';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import CardLayout from 'dashboard/components-next/CardLayout.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import { CHAT_ACTION_TOOLTIP_CLASS } from 'dashboard/helper/chatActionTooltip';

const props = defineProps({
  contact: { type: Object, required: true },
});
const { t } = useI18n();
const store = useStore();
const { contactDisplayName } = useContactName();
const candidates = ref([]);
const selected = ref(null);
const comparison = ref(null);
const confirmation = ref(null);
const isMerging = ref(false);
const summary = ref(null);
const fields = ['name', 'email', 'phoneNumber', 'documentNumber'];
const comparedContacts = computed(() => [
  { label: t('CONTACT_DUPLICATES.KEEP'), record: props.contact },
  { label: t('CONTACT_DUPLICATES.REMOVE'), record: selected.value },
]);
const candidateLabel = candidate =>
  hasUsableContactName(candidate.name)
    ? candidate.name
    : candidate.email ||
      candidate.phoneNumber ||
      candidate.documentNumber ||
      contactDisplayName(candidate);
const hasMultipleCandidates = computed(() => candidates.value.length > 1);
const candidateOptions = computed(() =>
  candidates.value.map(candidate => ({
    value: candidate.id,
    label: [
      candidateLabel(candidate),
      hasUsableContactName(candidate.name) ? candidate.email : '',
    ]
      .filter(Boolean)
      .join(' · '),
  }))
);

watch(
  [() => props.contact.id, ...fields.map(field => () => props.contact[field])],
  async (_, __, onCleanup) => {
    let active = true;
    onCleanup(() => {
      active = false;
    });
    candidates.value = [];
    selected.value = null;
    comparison.value?.close();
    confirmation.value?.close();
    if (!props.contact.id) return;
    try {
      const { data } = await ContactAPI.duplicates(props.contact.id);
      if (active) candidates.value = camelcaseKeys(data.payload);
    } catch {
      // Suggestions stay hidden when permissions or the request fail.
    }
  },
  { immediate: true }
);

const compare = async candidate => {
  selected.value = candidate;
  summary.value.querySelector('button').focus();
  comparison.value.open();
};

const merge = async () => {
  const childId = selected.value.id;
  isMerging.value = true;
  try {
    await store.dispatch('contacts/merge', {
      parentId: props.contact.id,
      childId,
    });
    candidates.value = candidates.value.filter(item => item.id !== childId);
    confirmation.value?.close();
    comparison.value?.close();
    useAlert(t('CONTACT_DUPLICATES.SUCCESS'));
  } catch {
    useAlert(t('CONTACT_DUPLICATES.ERROR'));
  } finally {
    isMerging.value = false;
  }
};
</script>

<template>
  <section v-if="candidates.length" ref="summary" class="min-w-0">
    <CardLayout
      layout="row"
      padding="compact"
      data-testid="contact-duplicates-summary"
      class="min-w-0 !bg-n-blue-2 !outline-n-blue-6 [&>div]:min-w-0 [&>div]:h-12 [&>div]:!gap-2 [&>div]:!px-3 [&>div]:!py-0"
    >
      <Icon icon="i-lucide-git-merge" class="size-4 shrink-0 text-n-blue-11" />
      <span
        class="min-w-0 text-sm font-medium text-n-slate-12"
        :class="hasMultipleCandidates ? 'flex-1 truncate' : 'shrink-0'"
      >
        {{
          t(
            'CONTACT_DUPLICATES.TITLE',
            { count: candidates.length },
            candidates.length
          )
        }}
      </span>
      <span
        v-if="!hasMultipleCandidates"
        v-tooltip="{
          content: candidateLabel(candidates[0]),
          popperClass: CHAT_ACTION_TOOLTIP_CLASS,
        }"
        class="min-w-0 flex-1 truncate text-sm text-n-slate-11"
      >
        {{ candidateLabel(candidates[0]) }}
      </span>
      <ComboBox
        v-if="hasMultipleCandidates"
        :options="candidateOptions"
        reset-on-select
        teleport
        menu-min-width="16rem"
        menu-max-width="calc(100vw - 2rem)"
        class="!w-auto shrink-0"
        @update:model-value="
          compare(candidates.find(candidate => candidate.id === $event))
        "
      >
        <template #trigger="{ toggle, open }">
          <Button
            intent="link"
            size="sm"
            class="min-h-11 md:min-h-0"
            :label="t('CONTACT_DUPLICATES.VIEW_ACTION')"
            :aria-label="t('CONTACT_DUPLICATES.VIEW_CANDIDATES')"
            :aria-expanded="open"
            aria-haspopup="listbox"
            @click="toggle"
            @keydown.down.prevent="toggle"
          />
        </template>
      </ComboBox>
      <Button
        v-else
        intent="link"
        size="sm"
        class="shrink-0 min-h-11 md:min-h-0"
        :label="t('CONTACT_DUPLICATES.COMPARE_ACTION')"
        :aria-label="
          t('CONTACT_DUPLICATES.COMPARE', {
            name: candidateLabel(candidates[0]),
          })
        "
        @click="compare(candidates[0])"
      />
    </CardLayout>
    <Dialog
      ref="comparison"
      width="2xl"
      body-scroll
      :title="t('CONTACT_DUPLICATES.COMPARISON')"
      :description="t('CONTACT_DUPLICATES.WARNING')"
      :confirm-button-label="t('CONTACT_DUPLICATES.MERGE')"
      :show-confirm-button="!!selected?.canMerge"
      @confirm="confirmation.open()"
    >
      <div
        v-if="selected"
        class="grid min-w-0 grid-cols-1 gap-4 md:grid-cols-2"
      >
        <CardLayout
          v-for="item in comparedContacts"
          :key="item.label"
          padding="compact"
          class="min-w-0 [&>div]:min-w-0"
        >
          <h4 class="m-0 text-sm font-medium text-n-slate-12">
            {{ item.label }}
          </h4>
          <dl class="m-0 flex min-w-0 flex-col gap-3">
            <div v-for="field in fields" :key="field" class="min-w-0">
              <dt class="text-xs text-n-slate-11">
                {{ t(`CONTACT_DUPLICATES.FIELDS.${field}`) }}
              </dt>
              <dd
                class="m-0 mt-1 text-sm text-n-slate-12 whitespace-normal break-normal"
              >
                {{ item.record[field] || t('CONTACT_DUPLICATES.EMPTY') }}
              </dd>
            </div>
          </dl>
        </CardLayout>
      </div>
      <p v-if="selected && !selected.canMerge" class="text-sm text-n-slate-11">
        {{ t('CONTACT_DUPLICATES.CANNOT_MERGE') }}
      </p>
      <template #footer>
        <div class="flex flex-col gap-2 sm:flex-row sm:gap-3">
          <Button
            intent="secondary"
            class="w-full min-h-11"
            type="button"
            :label="t('DIALOG.BUTTONS.CANCEL')"
            @click="comparison.close()"
          />
          <Button
            v-if="selected?.canMerge"
            intent="primary"
            class="w-full min-h-11 !bg-n-blue-11 !text-n-blue-1 hover:enabled:!brightness-100 focus-visible:!brightness-100"
            type="submit"
            :label="t('CONTACT_DUPLICATES.MERGE')"
          />
        </div>
      </template>
    </Dialog>
    <Dialog
      ref="confirmation"
      type="alert"
      overflow-y-auto
      :title="t('CONTACT_DUPLICATES.CONFIRM_TITLE')"
      :description="t('CONTACT_DUPLICATES.WARNING')"
      :confirm-button-label="t('CONTACT_DUPLICATES.CONFIRM')"
      :is-loading="isMerging"
      @confirm="merge"
    >
      <template #footer>
        <div class="flex flex-col gap-2 sm:flex-row sm:gap-3">
          <Button
            intent="secondary"
            class="w-full min-h-11"
            type="button"
            :disabled="isMerging"
            :label="t('DIALOG.BUTTONS.CANCEL')"
            @click="confirmation.close()"
          />
          <Button
            intent="destructive"
            class="w-full min-h-11 !bg-n-ruby-11 !text-n-ruby-1"
            type="submit"
            :is-loading="isMerging"
            :disabled="isMerging"
            :label="t('CONTACT_DUPLICATES.CONFIRM')"
          />
        </div>
      </template>
    </Dialog>
  </section>
</template>
