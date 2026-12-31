<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useRoute } from 'vue-router';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';

import LoadErrorNotice from 'next/LoadErrorNotice.vue';
import Editor from 'dashboard/components-next/Editor/Editor.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import IntersectionObserver from 'dashboard/components/IntersectionObserver.vue';
import ContactNoteItem from './components/ContactNoteItem.vue';

const props = defineProps({ compact: { type: Boolean, default: false } });
const { t } = useI18n();
const store = useStore();
const route = useRoute();

const noteContent = ref('');
const dialogRef = ref(null);
const hasError = ref(false);
const load = async () => {
  hasError.value = false;
  try {
    await store.dispatch('contactNotes/get', {
      contactId: route.params.contactId,
    });
  } catch {
    hasError.value = true;
  }
};
watch(
  () => route.params.contactId,
  () => {
    noteContent.value = '';
    dialogRef.value?.close();
    if (props.compact) load();
  },
  { immediate: true }
);

const currentUser = useMapGetter('getCurrentUser');
const notesByContact = useMapGetter('contactNotes/getAllNotesByContactId');
const metaByContact = useMapGetter('contactNotes/getMetaByContactId');
const uiFlags = useMapGetter('contactNotes/getUIFlags');
const isFetchingNotes = computed(() => uiFlags.value.isFetching);
const isFetchingMoreNotes = computed(() => uiFlags.value.isFetchingMore);
const isDeletingNote = computed(() => uiFlags.value.isDeleting);
const isCreatingNote = computed(() => uiFlags.value.isCreating);
const notes = computed(() => notesByContact.value(route.params.contactId));
const notesMeta = computed(() => metaByContact.value(route.params.contactId));
const hasMoreNotes = computed(
  () => notesMeta.value.page < notesMeta.value.totalPages
);
const hasLoadMoreFailed = ref(false);
const loadMoreObserverOptions = { rootMargin: '100px 0px 100px 0px' };

const loadMoreNotes = async () => {
  if (isFetchingNotes.value || isFetchingMoreNotes.value || !hasMoreNotes.value)
    return;
  const requestedContactId = route.params.contactId;
  hasLoadMoreFailed.value = false;
  try {
    await store.dispatch('contactNotes/get', {
      contactId: requestedContactId,
      page: notesMeta.value.page + 1,
    });
  } catch {
    if (route.params.contactId === requestedContactId)
      hasLoadMoreFailed.value = true;
  }
};

watch(
  () => route.params.contactId,
  () => {
    hasLoadMoreFailed.value = false;
  }
);

const getWrittenBy = note => {
  const isCurrentUser = note?.user?.id === currentUser.value.id;
  return isCurrentUser
    ? t('CONTACTS_LAYOUT.SIDEBAR.NOTES.YOU')
    : note?.user?.name || 'Assistant';
};

const openCreateModal = () => {
  noteContent.value = '';
  dialogRef.value?.open();
};

const closeCreateModal = () => {
  noteContent.value = '';
  dialogRef.value?.close();
};

const onAdd = async () => {
  if (!noteContent.value || isCreatingNote.value) return;
  const { contactId } = route.params;
  try {
    await store.dispatch('contactNotes/create', {
      content: noteContent.value,
      contactId,
    });
    if (route.params.contactId === contactId) closeCreateModal();
  } catch {
    if (route.params.contactId === contactId)
      useAlert(t('CONTACTS_LAYOUT.DETAILS.NOTE_SAVE_ERROR'));
  }
};

const onDelete = noteId => {
  if (!noteId) return;
  const { contactId } = route.params;
  store.dispatch('contactNotes/delete', { noteId, contactId });
};

const keyboardEvents = {
  '$mod+Enter': {
    action: onAdd,
    allowOnFocusedInput: true,
  },
};
useKeyboardEvents(keyboardEvents);
</script>

<template>
  <div class="flex flex-col gap-4">
    <div
      class="flex flex-wrap items-center justify-between gap-2"
      :class="{ 'px-6': !compact }"
    >
      <h4 v-if="compact" class="text-sm font-medium text-n-slate-12">
        {{ t('CONTACTS_LAYOUT.SIDEBAR.TABS.NOTES') }}
      </h4>
      <Button
        size="sm"
        intent="link"
        icon="i-lucide-plus"
        :label="t('CONTACTS_LAYOUT.SIDEBAR.NOTES.ADD_NOTE')"
        :disabled="isFetchingNotes"
        @click="openCreateModal"
      />
    </div>

    <LoadErrorNotice
      v-if="hasError"
      :title="t('CONTACTS_LAYOUT.DETAILS.LOAD_ERROR')"
      compact
      @retry="load"
    />
    <div
      v-else-if="isFetchingNotes"
      class="flex items-center justify-center py-10 text-n-slate-11"
    >
      <Spinner />
    </div>
    <div v-else-if="notes.length > 0">
      <ContactNoteItem
        v-for="note in notes"
        :key="note.id"
        class="py-4"
        :class="
          compact
            ? 'mb-2 rounded-xl border border-n-weak bg-n-alpha-1 px-4 dark:bg-n-solid-2'
            : 'mx-6'
        "
        :note="note"
        :written-by="getWrittenBy(note)"
        allow-delete
        :is-loading="isDeletingNote"
        @delete="onDelete"
      />
      <div
        v-if="isFetchingMoreNotes"
        class="flex justify-center py-4 text-n-slate-11"
      >
        <Spinner />
      </div>
      <div v-else-if="hasLoadMoreFailed" class="flex justify-center py-4">
        <Button
          intent="secondary"
          size="sm"
          icon="i-lucide-cloud-download"
          :label="t('CONTACTS_LAYOUT.LOAD_MORE')"
          @click="loadMoreNotes"
        />
      </div>
      <IntersectionObserver
        v-else-if="hasMoreNotes && !isDeletingNote"
        :options="loadMoreObserverOptions"
        @observed="loadMoreNotes"
      />
    </div>
    <p v-else class="text-sm text-n-slate-11" :class="{ 'px-6': !compact }">
      {{
        compact
          ? t('CONTACTS_LAYOUT.DETAILS.NO_NOTES')
          : t('CONTACTS_LAYOUT.SIDEBAR.NOTES.EMPTY_STATE')
      }}
    </p>

    <Dialog
      ref="dialogRef"
      type="edit"
      width="lg"
      :title="t('CONTACTS_LAYOUT.SIDEBAR.NOTES.ADD_NOTE')"
      :confirm-button-label="t('CONTACTS_LAYOUT.SIDEBAR.NOTES.SAVE')"
      :disable-confirm-button="!noteContent || isCreatingNote"
      :is-loading="isCreatingNote"
      @confirm="onAdd"
      @close="noteContent = ''"
    >
      <Editor
        v-model="noteContent"
        focus-on-mount
        :placeholder="t('CONTACTS_LAYOUT.SIDEBAR.NOTES.PLACEHOLDER')"
        class="[&>div]:!border-transparent [&>div]:px-3 [&>div]:py-2"
      />
    </Dialog>
  </div>
</template>
