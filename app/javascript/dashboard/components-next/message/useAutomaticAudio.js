import { computed, inject, onBeforeUnmount, provide, ref, watch } from 'vue';
import {
  useDocumentVisibility,
  useIntersectionObserver,
  useTimeoutFn,
} from '@vueuse/core';

export const MAX_AUDIOS_PER_OPENING = 5;
export const VISIBLE_BEFORE_READING_MS = 1500;
const BOTTOM_PIN_THRESHOLD = 80;
const QueueKey = Symbol('AutomaticAudioQueue');

/**
 * Lets the open conversation read its short audios: a few per opening and one after another.
 * Only the conversation provides it, so previews, lists and search never read an audio on their own.
 */
export function provideAutomaticAudioQueue(conversationId, panel) {
  const started = ref(0);
  const isFull = computed(() => started.value >= MAX_AUDIOS_PER_OPENING);
  let waiting = [];
  let running = null;

  const next = () => {
    if (running || isFull.value || !waiting.length) return;
    running = waiting.shift();
    started.value += 1;
    running();
  };
  const add = read => {
    if (running === read || waiting.includes(read)) return;
    waiting.push(read);
    next();
  };
  const remove = read => {
    waiting = waiting.filter(item => item !== read);
    if (running !== read) return;
    running = null;
    next();
  };
  // Call it before the text is drawn; the returned function keeps the end of the chat in view.
  const holdBottom = () => {
    const el = panel.value;
    if (!el) return () => {};
    const isAtBottom =
      el.scrollHeight - el.scrollTop - el.clientHeight <= BOTTOM_PIN_THRESHOLD;
    return behavior => {
      if (isAtBottom) el.scrollTo({ top: el.scrollHeight, behavior });
    };
  };

  watch(conversationId, () => {
    waiting = [];
    running = null;
    started.value = 0;
  });

  provide(QueueKey, { add, remove, isFull, holdBottom });
}

/**
 * Asks for an audio once it has been on screen for a moment, with the browser tab active.
 * The server has the last word: `isAllowed` only avoids asking in vain.
 */
export function useAutomaticAudio({ target, isAllowed, isWorking, read }) {
  const queue = inject(QueueKey, null);
  const isStarted = ref(false);
  const isOnScreen = ref(false);
  const tab = useDocumentVisibility();
  const isPending = computed(
    () =>
      Boolean(queue) &&
      isAllowed.value &&
      !isStarted.value &&
      !queue.isFull.value
  );

  const start = () => {
    isStarted.value = true;
    read();
  };
  const timer = useTimeoutFn(
    () => queue.add(start),
    VISIBLE_BEFORE_READING_MS,
    { immediate: false }
  );

  useIntersectionObserver(
    computed(() => (isPending.value ? target.value : null)),
    entries => {
      isOnScreen.value = entries.at(-1).isIntersecting;
    },
    { threshold: 0.6 }
  );
  watch(
    () => isPending.value && isOnScreen.value && tab.value === 'visible',
    isBeingRead => {
      if (isBeingRead) {
        timer.start();
        return;
      }
      timer.stop();
      if (!isStarted.value) queue?.remove(start);
    }
  );
  watch(isWorking, working => {
    if (!working) queue?.remove(start);
  });
  onBeforeUnmount(() => queue?.remove(start));

  return { isPending, holdBottom: () => queue?.holdBottom() };
}
