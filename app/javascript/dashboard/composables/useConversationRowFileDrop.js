import { onBeforeUnmount, ref, watch } from 'vue';
import { useEventListener } from '@vueuse/core';
import {
  FILE_DRAG_HOVER_DELAY,
  isFileDrag,
  useConversationFileDrop,
} from './useConversationFileDrop';

export const useConversationRowFileDrop = (
  conversationId,
  openConversation
) => {
  const context = useConversationFileDrop();
  const isFileDragOver = ref(false);
  let hoverTimer;

  const resetFileDrag = () => {
    clearTimeout(hoverTimer);
    hoverTimer = null;
    isFileDragOver.value = false;
  };

  const onFileDragOver = event => {
    if (!context || !isFileDrag(event)) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = 'copy';
    isFileDragOver.value = true;
    if (hoverTimer) return;
    hoverTimer = setTimeout(openConversation, FILE_DRAG_HOVER_DELAY);
  };

  const onFileDragLeave = event => {
    if (event.currentTarget.contains(event.relatedTarget)) return;
    resetFileDrag();
  };

  const onFileDrop = async event => {
    if (!context || !isFileDrag(event)) return;
    event.preventDefault();
    event.stopPropagation();
    resetFileDrag();
    const files = Array.from(event.dataTransfer.files);
    if (!files.length) return;
    const drop = { conversationId: conversationId.value, files };
    context.pendingDrop.value = drop;
    try {
      const failure = await openConversation();
      if (failure && context.pendingDrop.value === drop) {
        context.pendingDrop.value = null;
      }
    } catch (error) {
      if (context.pendingDrop.value === drop) context.pendingDrop.value = null;
      throw error;
    }
  };

  watch(conversationId, resetFileDrag);
  useEventListener(document, 'drop', resetFileDrag, { capture: true });
  useEventListener(document, 'dragend', resetFileDrag);
  onBeforeUnmount(resetFileDrag);

  return {
    isFileDragOver,
    onFileDragOver,
    onFileDragLeave,
    onFileDrop,
    resetFileDrag,
  };
};
