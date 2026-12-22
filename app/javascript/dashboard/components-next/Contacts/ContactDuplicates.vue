<script setup>
import { ref, watch } from 'vue';
import camelcaseKeys from 'camelcase-keys';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import ContactAPI from 'dashboard/api/contacts';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const props = defineProps({
  contact: { type: Object, required: true },
});
const { t } = useI18n();
const store = useStore();
const candidates = ref([]);
const selected = ref(null);
const comparison = ref(null);
const confirmation = ref(null);
const isMerging = ref(false);
const fields = ['name', 'email', 'phoneNumber', 'documentNumber'];

watch(
  () => [props.contact.id, ...fields.map(field => props.contact[field])],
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
  <section v-if="candidates.length" class="px-3 py-2">
    <h3 class="text-xs font-medium text-n-slate-12">
      {{ t('CONTACT_DUPLICATES.TITLE', { count: candidates.length }) }}
    </h3>
    <ul class="m-0 mt-2 p-0 list-none flex flex-col gap-1">
      <li v-for="candidate in candidates" :key="candidate.id">
        <Button
          intent="tertiary"
          size="sm"
          justify="start"
          class="w-full min-w-0"
          :label="
            t('CONTACT_DUPLICATES.COMPARE', {
              name:
                candidate.name ||
                candidate.email ||
                candidate.phoneNumber ||
                candidate.documentNumber,
            })
          "
          @click="compare(candidate)"
        />
      </li>
    </ul>
    <Dialog
      ref="comparison"
      width="2xl"
      :title="t('CONTACT_DUPLICATES.COMPARISON')"
      :description="t('CONTACT_DUPLICATES.WARNING')"
      :confirm-button-label="t('CONTACT_DUPLICATES.MERGE')"
      :show-confirm-button="!!selected?.canMerge"
      @confirm="confirmation.open()"
    >
      <table v-if="selected" class="w-full table-fixed text-sm text-start">
        <thead>
          <tr class="text-n-slate-12">
            <th class="p-2 text-start">{{ t('CONTACT_DUPLICATES.FIELD') }}</th>
            <th class="p-2 text-start">{{ t('CONTACT_DUPLICATES.KEEP') }}</th>
            <th class="p-2 text-start">{{ t('CONTACT_DUPLICATES.REMOVE') }}</th>
          </tr>
        </thead>
        <tbody class="text-n-slate-11">
          <tr v-for="field in fields" :key="field">
            <th class="p-2 text-start font-normal">
              {{ t(`CONTACT_DUPLICATES.FIELDS.${field}`) }}
            </th>
            <td class="p-2 break-words">
              {{ contact[field] || t('CONTACT_DUPLICATES.EMPTY') }}
            </td>
            <td class="p-2 break-words">
              {{ selected[field] || t('CONTACT_DUPLICATES.EMPTY') }}
            </td>
          </tr>
        </tbody>
      </table>
      <p v-if="selected && !selected.canMerge" class="text-sm text-n-slate-11">
        {{ t('CONTACT_DUPLICATES.CANNOT_MERGE') }}
      </p>
    </Dialog>
    <Dialog
      ref="confirmation"
      type="alert"
      :title="t('CONTACT_DUPLICATES.CONFIRM_TITLE')"
      :description="t('CONTACT_DUPLICATES.WARNING')"
      :confirm-button-label="t('CONTACT_DUPLICATES.CONFIRM')"
      :is-loading="isMerging"
      @confirm="merge"
    />
  </section>
</template>
