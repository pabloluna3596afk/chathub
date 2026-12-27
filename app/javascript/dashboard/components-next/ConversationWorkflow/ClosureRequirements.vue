<script setup>
import { computed, ref, watch, nextTick } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';
import { useEmitter } from 'dashboard/composables/emitter';
import { useAlert } from 'dashboard/composables';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import ConversationAPI from 'dashboard/api/conversations';
import CustomAttribute from 'dashboard/components/CustomAttribute.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({ conversation: { type: Object, required: true } });
const store = useStore();
const { t } = useI18n();
const { currentAccount } = useAccount();
const definitions = useMapGetter('attributes/getAttributes');
const contacts = useMapGetter('contacts/getContact');
const contact = computed(() =>
  contacts.value(props.conversation.meta?.sender?.id)
);
const request = useAbortableRequest();
const errors = ref([]);
const failed = ref(false);
const root = ref(null);
const editing = ref(null);
const editors = ref({});
const highlighted = ref(false);
const saving = ref(false);

const load = async () => {
  if (!props.conversation.id || props.conversation.status === 'resolved') {
    request.abort();
    errors.value = [];
    failed.value = false;
    return;
  }
  failed.value = false;
  try {
    const response = await request.run(signal =>
      ConversationAPI.getClosureRequirements(props.conversation.id, signal)
    );
    if (response) errors.value = response.data.errors;
  } catch {
    failed.value = true;
  }
};

watch(
  () =>
    JSON.stringify([
      props.conversation.id,
      props.conversation.status,
      props.conversation.custom_attributes,
      props.conversation.labels,
      props.conversation.priority,
      props.conversation.inbox_id,
      props.conversation.meta?.assignee?.id,
      props.conversation.meta?.assignee?.type,
      props.conversation.meta?.assignee_type,
      props.conversation.meta?.team?.id,
      contact.value?.custom_attributes,
      contact.value?.name,
      contact.value?.email,
      contact.value?.phone_number,
      contact.value?.identifier,
      contact.value?.additional_attributes,
      props.conversation.messages?.filter(message => message.private).at(-1)
        ?.id,
      currentAccount.value?.settings,
    ]),
  () => {
    if (!saving.value) load();
  },
  { immediate: true }
);

const requirementKey = error =>
  `${error.attribute_model}:${error.attribute_key || error.code}:${error.label || ''}`;

const items = computed(() => {
  const seen = new Set();
  return errors.value
    .filter(error => {
      const key = requirementKey(error);
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    })
    .map(error => ({
      ...error,
      id: requirementKey(error),
      definition: (definitions.value || []).find(
        definition =>
          definition.attribute_key === error.attribute_key &&
          definition.attribute_model === `${error.attribute_model}_attribute`
      ),
    }));
});

const missingFieldCount = computed(
  () => items.value.filter(item => item.attribute_key).length
);

const complete = async item => {
  editing.value = item.id;
  await nextTick();
  editors.value[item.id]?.onEdit();
};

const save = async (item, key, value) => {
  saving.value = true;
  try {
    if (item.attribute_model === 'contact') {
      await store.dispatch('contacts/update', {
        id: props.conversation.meta.sender.id,
        customAttributes: { [key]: value },
      });
    } else {
      await store.dispatch('updateCustomAttributes', {
        conversationId: props.conversation.id,
        customAttributes: { [key]: value },
      });
    }
    editing.value = null;
    await nextTick();
    await load();
  } catch {
    useAlert(t('BUSINESS_RULES.CLOSURE.SAVE_ERROR'));
  } finally {
    saving.value = false;
  }
};

const explanation = item => {
  if (item.attribute_key)
    return item.definition?.attribute_display_name || item.attribute_key;
  if (item.code === 'require_private_note')
    return t('BUSINESS_RULES.STATUS_ERRORS.missing_private_note');
  if (item.code === 'require_assignee_on_status')
    return t('BUSINESS_RULES.STATUS_ERRORS.missing_assignee');
  return t('BUSINESS_RULES.STATUS_ERRORS.forbidden_label', {
    label: item.label,
  });
};

useEmitter(BUS_EVENTS.FOCUS_CLOSURE_REQUIREMENTS, async id => {
  if (id !== props.conversation.id) return;
  await load();
  await nextTick();
  highlighted.value = true;
  root.value?.scrollIntoView({ block: 'nearest' });
  root.value?.focus();
});
</script>

<template>
  <section
    v-if="items.length || failed"
    ref="root"
    tabindex="-1"
    aria-live="polite"
    class="m-3 rounded-xl border border-n-amber-6 bg-n-amber-2 p-3 text-sm outline-none"
    :class="{ 'ring-2 ring-n-amber-8': highlighted }"
    @focusout="highlighted = false"
  >
    <template v-if="failed">
      <p class="mb-1 text-n-slate-12">
        {{ t('BUSINESS_RULES.CLOSURE.LOAD_ERROR') }}
      </p>
      <Button
        intent="link"
        :label="t('BUSINESS_RULES.CLOSURE.RETRY')"
        @click="load"
      />
    </template>
    <template v-else>
      <h3 class="mb-1 text-sm font-semibold text-n-slate-12">
        {{
          missingFieldCount
            ? t(
                'BUSINESS_RULES.CLOSURE.TITLE',
                { count: missingFieldCount },
                missingFieldCount
              )
            : t('BUSINESS_RULES.CLOSURE.BLOCKED_TITLE')
        }}
      </h3>
      <div v-for="item in items" :key="item.id" class="py-1">
        <CustomAttribute
          v-if="editing === item.id && item.definition"
          :ref="element => (editors[item.id] = element)"
          :label="explanation(item)"
          :attribute-key="item.attribute_key"
          :attribute-type="item.definition.attribute_display_type"
          :values="item.definition.attribute_values || []"
          :attribute-regex="item.definition.regex_pattern"
          :regex-cue="item.definition.regex_cue"
          show-actions
          @update="(key, value) => save(item, key, value)"
        />
        <div v-else class="flex min-h-7 items-center justify-between gap-2">
          <span class="text-n-slate-11">{{ explanation(item) }}</span>
          <Button
            v-if="item.definition"
            intent="link"
            :disabled="saving"
            :label="t('BUSINESS_RULES.CLOSURE.COMPLETE')"
            @click="complete(item)"
          />
        </div>
      </div>
    </template>
  </section>
</template>
