import { computed, ref, shallowRef, watch, onBeforeUnmount } from 'vue';
import { useEventListener, useMediaQuery } from '@vueuse/core';
import ConversationAPI from 'dashboard/api/conversations';
import { getLastMessage } from 'dashboard/helper/conversationHelper';

const ROW = '[data-conversation-preview-id]';
const CHANNEL = '[data-conversation-channel]';
const ROW_TEXT = '[data-message-preview]';
const CACHE_LIFETIME = 30_000;

const isAudioWithoutText = ({ attachments, content }) =>
  !content &&
  !!attachments?.length &&
  attachments.every(
    ({ file_type: type, transcribed_text: text }) => type === 'audio' && !text
  );

// The card only earns its place when it says something the row does not already show.
const repeatsRow = (target, messages) => {
  if (!messages.length) return false;
  if (messages.every(isAudioWithoutText)) return true;
  const [message] = messages;
  if (
    messages.length > 1 ||
    message.attachments?.length ||
    message.content_attributes?.email
  )
    return false;
  const text = target.querySelector(ROW_TEXT);
  return !!text && text.scrollWidth <= text.clientWidth;
};

export function useConversationHoverPreview(listRef, conversations, disabled) {
  const canHover = useMediaQuery('(any-hover: hover) and (any-pointer: fine)');
  const row = shallowRef(null);
  const mode = ref('desktop');
  const conversationId = ref(null);
  const messages = ref([]);
  const conversation = computed(() =>
    conversations.value.find(item => item.id === conversationId.value)
  );
  const cache = new Map();
  let timer;
  let request;

  const hide = () => {
    clearTimeout(timer);
    request?.abort();
    request = null;
    row.value?.removeAttribute('aria-describedby');
    row.value = null;
    conversationId.value = null;
    messages.value = [];
  };

  const show = async (target, touch = false) => {
    if (!target.isConnected || (!touch && !canHover.value) || disabled.value)
      return;
    if (
      !touch &&
      listRef.value.querySelector(`${CHANNEL}:hover, ${CHANNEL}:focus`)
    )
      return;
    const item = conversations.value.find(
      value => String(value.id) === target.dataset.conversationPreviewId
    );
    if (!item) return;
    const bounds = listRef.value.getBoundingClientRect();
    // Keep the list unobstructed when an expanded list reaches the viewport edge.
    if (!touch && window.innerWidth - bounds.right < 356) return;
    request?.abort();
    row.value?.removeAttribute('aria-describedby');
    row.value = target;
    mode.value = touch ? 'touch' : 'desktop';
    conversationId.value = item.id;
    if (!touch)
      target.setAttribute('aria-describedby', 'conversation-hover-preview');
    const last = getLastMessage(item);
    messages.value = last && last.message_type !== 2 ? [last] : [];
    if (item.unread_count <= 1) {
      if (!touch && repeatsRow(target, messages.value)) hide();
      return;
    }

    const fingerprint = `${last?.id}:${item.unread_count}:${item.agent_last_seen_at}`;
    const saved = cache.get(item.id);
    if (saved?.fingerprint === fingerprint && saved.expires > Date.now()) {
      messages.value = saved.messages;
      if (!touch && repeatsRow(target, saved.messages)) hide();
      return;
    }
    const controller = new AbortController();
    request = controller;
    try {
      const { data } = await ConversationAPI.getPreview(
        item.id,
        controller.signal
      );
      if (controller.signal.aborted) return;
      cache.set(item.id, {
        fingerprint,
        messages: data.payload,
        expires: Date.now() + CACHE_LIFETIME,
      });
      if (cache.size > 50) cache.delete(cache.keys().next().value);
      if (conversationId.value === item.id) {
        messages.value = data.payload;
        if (!touch && repeatsRow(target, data.payload)) hide();
      }
    } catch {
      // The list's last message stays visible if the optional history request fails.
    } finally {
      if (request === controller) request = null;
    }
  };

  const schedule = (target, delay) => {
    clearTimeout(timer);
    if (!target || target === row.value) return;
    timer = setTimeout(() => show(target), delay);
  };
  const findRow = target => target?.closest?.(ROW);
  useEventListener(listRef, 'pointerover', event => {
    if (event.pointerType !== 'mouse' || event.buttons) return;
    if (event.target.closest(CHANNEL)) {
      hide();
      return;
    }
    const target = findRow(event.target);
    if (
      target === findRow(event.relatedTarget) &&
      !event.relatedTarget?.closest?.(CHANNEL)
    )
      return;
    schedule(target, row.value ? 120 : 350);
  });
  useEventListener(listRef, 'pointerout', event => {
    if (mode.value === 'desktop' && !findRow(event.relatedTarget)) hide();
  });
  useEventListener(listRef, 'focusin', event => {
    if (event.target.closest(CHANNEL)) hide();
    if (event.target.matches(ROW)) schedule(event.target, 0);
  });
  useEventListener(listRef, 'focusout', event => {
    if (mode.value === 'desktop' && !findRow(event.relatedTarget)) hide();
  });
  ['pointerdown', 'click', 'contextmenu', 'dragstart', 'dragenter'].forEach(
    type =>
      useEventListener(
        listRef,
        type,
        () => {
          if (type !== 'contextmenu' || mode.value === 'desktop') hide();
        },
        { capture: true }
      )
  );
  useEventListener(
    window,
    'scroll',
    () => {
      if (mode.value === 'desktop') hide();
    },
    { capture: true, passive: true }
  );
  useEventListener(window, 'resize', () => {
    if (mode.value === 'desktop') hide();
  });
  useEventListener(window, 'keydown', event => {
    if (event.key === 'Escape') hide();
  });
  watch(disabled, hide);
  watch(canHover, () => {
    if (mode.value === 'desktop') hide();
  });
  watch(
    () => {
      const item = conversation.value;
      return {
        id: item?.id,
        fingerprint: item
          ? `${getLastMessage(item)?.id}:${item.unread_count}:${item.agent_last_seen_at}`
          : null,
      };
    },
    (value, previous) => {
      if (
        row.value &&
        (!value.id ||
          (value.id === previous?.id &&
            value.fingerprint !== previous.fingerprint))
      )
        hide();
    }
  );
  onBeforeUnmount(hide);

  const referenceNode = () => ({
    contextElement: row.value,
    getBoundingClientRect: () => {
      const list = listRef.value.getBoundingClientRect();
      const bounds = row.value.getBoundingClientRect();
      return new DOMRect(list.right, bounds.top, 0, bounds.height);
    },
  });

  return {
    conversation,
    messages,
    row,
    mode,
    referenceNode,
    hide,
    showTouch: target => show(target, true),
  };
}
