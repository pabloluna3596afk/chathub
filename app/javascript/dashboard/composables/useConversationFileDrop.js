import { inject, provide, shallowRef, watch } from 'vue';

export const CONVERSATION_FILE_DROP = Symbol('conversation-file-drop');
export const CONVERSATION_DROP_TARGET = Symbol('conversation-drop-target');
export const FILE_DRAG_HOVER_DELAY = 700;
export const FILE_DRAG_EDGE_SIZE = 60;
export const FILE_DRAG_MAX_SCROLL_SPEED = 720;

export const isFileDrag = event =>
  Array.from(event.dataTransfer?.types || []).includes('Files');

export const provideConversationFileDrop = accountId => {
  const pendingDrop = shallowRef(null);
  watch(accountId, () => {
    pendingDrop.value = null;
  });
  const context = { pendingDrop };
  provide(CONVERSATION_FILE_DROP, context);
  return context;
};

export const useConversationFileDrop = () =>
  inject(CONVERSATION_FILE_DROP, null);
