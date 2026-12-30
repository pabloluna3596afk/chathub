<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { picoSearch } from 'shared/helpers/textSearch';
import { useStore } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useAssistantSettings } from '../settings/useAssistantSettings';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import SearchInput from 'dashboard/components-next/input/SearchInput.vue';
import Button from 'dashboard/components-next/button/Button.vue';

import SettingsPageLayout from 'dashboard/components-next/captain/pageComponents/assistant/settings/SettingsPageLayout.vue';
import SuggestedRules from 'dashboard/components-next/captain/assistant/SuggestedRules.vue';
import AddNewRulesInput from 'dashboard/components-next/captain/assistant/AddNewRulesInput.vue';
import AddNewRulesDialog from 'dashboard/components-next/captain/assistant/AddNewRulesDialog.vue';
import RuleCard from 'dashboard/components-next/captain/assistant/RuleCard.vue';
import SaveBar from 'dashboard/components-next/SaveBar.vue';
import { usePageSaveSection } from 'dashboard/composables/usePageSave';
import BulkSelectBar from 'dashboard/components-next/captain/assistant/BulkSelectBar.vue';
import { getSuggestedRules } from '../suggestedRules';

const { t } = useI18n();
const store = useStore();
const { uiSettings, updateUISettings } = useUISettings();
const { assistantId, assistant } = useAssistantSettings();

const searchQuery = ref('');
const isSaving = ref(false);
const saveError = ref('');
const deleteDialog = ref(null);
const deleteIds = ref([]);

const requestDelete = ids => {
  if (isSaving.value) return;
  deleteIds.value = [...ids];
  deleteDialog.value.open();
};
const newInlineRule = ref('');
const newDialogRule = ref('');

// Keep the list the editor was opened with, even if another consumer refreshes the store.
const originalRules = ref(null);
const serverRules = ref([]);
watch(
  [assistantId, () => assistant.value?.response_guidelines],
  ([id, rules], [previousId] = []) => {
    if (id !== previousId || originalRules.value === null) {
      originalRules.value = rules ? [...rules] : null;
      serverRules.value = [...(rules || [])];
    }
  },
  { immediate: true }
);
const guidelinesContent = computed(() => originalRules.value || []);

const displayGuidelines = computed(() =>
  guidelinesContent.value.map((c, idx) => ({ id: idx, content: c }))
);

const guidelinesExample = computed(() => getSuggestedRules(t));

const filteredGuidelines = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return displayGuidelines.value;
  return picoSearch(displayGuidelines.value, query, ['content']);
});

const shouldShowSuggestedRules = computed(() => {
  return uiSettings.value?.show_response_guidelines_suggestions !== false;
});

const closeSuggestedRules = () => {
  updateUISettings({ show_response_guidelines_suggestions: false });
};

// Bulk selection & hover state
const bulkSelectedIds = ref(new Set());
const hoveredCard = ref(null);

watch(assistantId, () => {
  bulkSelectedIds.value = new Set();
  hoveredCard.value = null;
});

const handleRuleSelect = id => {
  const selected = new Set(bulkSelectedIds.value);
  selected[selected.has(id) ? 'delete' : 'add'](id);
  bulkSelectedIds.value = selected;
};

const handleRuleHover = (isHovered, id) => {
  hoveredCard.value = isHovered ? id : null;
};

const buildSelectedCountLabel = computed(() => {
  const count = displayGuidelines.value.length || 0;
  const isAllSelected = bulkSelectedIds.value.size === count && count > 0;
  return isAllSelected
    ? t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.BULK_ACTION.UNSELECT_ALL', {
        count,
      })
    : t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.BULK_ACTION.SELECT_ALL', {
        count,
      });
});

const selectedCountLabel = computed(() => {
  return t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.BULK_ACTION.SELECTED', {
    count: bulkSelectedIds.value.size,
  });
});

const saveGuidelines = async list => {
  const targetAssistantId = assistantId.value;
  await store.dispatch('captainAssistants/update', {
    id: targetAssistantId,
    assistant: {
      response_guidelines: list,
      expected_response_guidelines: [...serverRules.value],
    },
  });
  if (assistantId.value === targetAssistantId) {
    originalRules.value = [...list];
    serverRules.value = [...list];
  }
};

const addGuideline = async content => {
  originalRules.value = [...guidelinesContent.value, content];
  return true;
};
const editGuideline = ({ id, content }) => {
  originalRules.value = guidelinesContent.value.map((rule, index) =>
    index === id ? content : rule
  );
  return true;
};
const bulkDeleteGuidelines = async () => {
  originalRules.value = guidelinesContent.value.filter(
    (_, index) => !deleteIds.value.includes(index)
  );
  bulkSelectedIds.value = new Set();
  deleteDialog.value.close();
  return true;
};
const addAllExample = async () => {
  originalRules.value = [
    ...guidelinesContent.value,
    ...guidelinesExample.value.map(item => item.content),
  ];
  closeSuggestedRules();
  return true;
};
const hasChanges = computed(
  () =>
    JSON.stringify(guidelinesContent.value) !==
    JSON.stringify(serverRules.value)
);
const discard = () => {
  originalRules.value = [...serverRules.value];
  saveError.value = '';
  bulkSelectedIds.value = new Set();
};
const saveSection = async () => {
  if (guidelinesContent.value.some(rule => !rule.trim())) return false;
  isSaving.value = true;
  saveError.value = '';
  try {
    await saveGuidelines([...guidelinesContent.value]);
    useAlert(t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.API.UPDATE.SUCCESS'));
    return true;
  } catch (error) {
    saveError.value =
      error.message ||
      t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.API.UPDATE.ERROR');
    return false;
  } finally {
    isSaving.value = false;
  }
};
const managed = usePageSaveSection({
  hasChanges,
  save: saveSection,
  discard,
  label: () => t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.TITLE'),
});
</script>

<template>
  <SettingsPageLayout
    :heading="t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.TITLE')"
    :description="t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.DESCRIPTION')"
  >
    <p v-if="saveError" role="alert" class="text-sm text-n-ruby-11">
      {{ saveError }}
    </p>
    <SuggestedRules
      v-if="shouldShowSuggestedRules"
      :title="t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.TITLE')"
      :items="guidelinesExample"
      @add="addAllExample"
      @close="closeSuggestedRules"
    >
      <template #default="{ item }">
        <div class="flex items-center justify-between w-full">
          <span class="text-sm text-n-slate-12">
            {{ item.content }}
          </span>
          <Button
            :label="
              t(
                'CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.SUGGESTED.ADD_SINGLE'
              )
            "
            ghost
            xs
            slate
            class="!text-sm !text-n-slate-11 flex-shrink-0"
            @click="addGuideline(item.content)"
          />
        </div>
      </template>
    </SuggestedRules>
    <div class="flex flex-col gap-4">
      <div class="flex justify-between items-center">
        <BulkSelectBar
          v-model="bulkSelectedIds"
          :all-items="displayGuidelines"
          :select-all-label="buildSelectedCountLabel"
          :selected-count-label="selectedCountLabel"
          :delete-label="
            t(
              'CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.BULK_ACTION.BULK_DELETE_BUTTON'
            )
          "
          @bulk-delete="requestDelete(bulkSelectedIds)"
        >
          <template #default-actions>
            <AddNewRulesDialog
              v-model="newDialogRule"
              :placeholder="
                t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.NEW.PLACEHOLDER')
              "
              :button-label="
                t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.NEW.TITLE')
              "
              :confirm-label="
                t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.NEW.CREATE')
              "
              :cancel-label="
                t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.NEW.CANCEL')
              "
              @add="addGuideline"
            />
            <!-- Will enable this feature in future -->
            <!-- <div class="h-4 w-px bg-n-strong" />
            <Button
              :label="
                t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.NEW.TEST_ALL')
              "
              sm
              ghost
              slate
            /> -->
          </template>
        </BulkSelectBar>
        <div
          v-if="displayGuidelines.length && bulkSelectedIds.size === 0"
          class="max-w-[22.5rem] w-full min-w-0"
        >
          <SearchInput
            v-model="searchQuery"
            :placeholder="
              t(
                'CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.LIST.SEARCH_PLACEHOLDER'
              )
            "
          />
        </div>
      </div>
      <div v-if="displayGuidelines.length === 0" class="mt-1 mb-2">
        <span class="text-n-slate-11 text-sm">
          {{ t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.EMPTY_MESSAGE') }}
        </span>
      </div>
      <div v-else-if="filteredGuidelines.length === 0" class="mt-1 mb-2">
        <span class="text-n-slate-11 text-sm">
          {{ t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.SEARCH_EMPTY_MESSAGE') }}
        </span>
      </div>
      <div v-else class="flex flex-col gap-2">
        <RuleCard
          v-for="guideline in filteredGuidelines"
          :id="guideline.id"
          :key="guideline.id"
          deferred
          :content="guideline.content"
          :is-selected="bulkSelectedIds.has(guideline.id)"
          :selectable="hoveredCard === guideline.id || bulkSelectedIds.size > 0"
          @select="handleRuleSelect"
          @hover="isHovered => handleRuleHover(isHovered, guideline.id)"
          @edit="editGuideline"
          @draft="editGuideline"
          @delete="id => requestDelete([id])"
        />
      </div>
      <AddNewRulesInput
        v-model="newInlineRule"
        :placeholder="
          t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.SUGGESTED.PLACEHOLDER')
        "
        :label="t('CAPTAIN.ASSISTANTS.RESPONSE_GUIDELINES.ADD.SUGGESTED.SAVE')"
        @add="addGuideline"
      />
    </div>
    <Dialog
      ref="deleteDialog"
      type="alert"
      :title="
        deleteIds.length === 1
          ? t('CAPTAIN.PERSISTENCE.DELETE_SINGLE_TITLE')
          : t('CAPTAIN.PERSISTENCE.DELETE_TITLE')
      "
      :description="
        deleteIds.length === 1
          ? t('CAPTAIN.PERSISTENCE.DELETE_SINGLE_DESCRIPTION')
          : t('CAPTAIN.PERSISTENCE.DELETE_DESCRIPTION', {
              count: deleteIds.length,
            })
      "
      :is-loading="isSaving"
      @confirm="bulkDeleteGuidelines"
    />
    <SaveBar
      v-if="!managed"
      :has-changes="hasChanges"
      :saving="isSaving"
      :error="saveError"
      @save="saveSection"
      @discard="discard"
    />
  </SettingsPageLayout>
</template>
