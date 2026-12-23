import { computed, ref, watch, onBeforeUnmount } from 'vue';

export const PANEL_AUTOSAVE_DELAY = 650;
const UNDO_LIMIT = 20;

export const usePanelAutosave = (
  form,
  { enabled, persist, canSave = computed(() => true) }
) => {
  const serialized = computed(() => JSON.stringify(form.value));
  const saved = ref(serialized.value);
  const saving = ref(false);
  const error = ref(null);
  const history = ref([]);
  const pending = computed(() => serialized.value !== saved.value);
  const conflict = computed(() => error.value?.response?.status === 409);
  let observed = serialized.value;
  let requested = null;
  let flight = null;
  let timer;
  let interaction = null;

  const saveNow = () => {
    clearTimeout(timer);
    if (flight) return flight;
    if (
      !enabled.value ||
      !canSave.value ||
      interaction ||
      conflict.value ||
      !requested
    )
      return Promise.resolve();
    saving.value = true;
    flight = (async () => {
      while (requested && enabled.value && canSave.value && !interaction) {
        const snapshot = requested;
        requested = null;
        error.value = null;
        try {
          // Every write consumes the lock version returned by the preceding write.
          // eslint-disable-next-line no-await-in-loop
          await persist(JSON.parse(snapshot));
          saved.value = snapshot;
        } catch (failure) {
          requested = requested || snapshot;
          error.value = failure;
          break;
        }
      }
    })().finally(() => {
      saving.value = false;
      flight = null;
    });
    return flight;
  };
  const queue = snapshot => {
    requested = snapshot;
    clearTimeout(timer);
    if (!interaction) timer = setTimeout(saveNow, PANEL_AUTOSAVE_DELAY);
  };
  const remember = snapshot => {
    history.value = [...history.value.slice(-(UNDO_LIMIT - 1)), snapshot];
  };
  const reset = () => {
    clearTimeout(timer);
    observed = serialized.value;
    saved.value = observed;
    requested = null;
    history.value = [];
    error.value = null;
  };
  watch(serialized, next => {
    if (!enabled.value || interaction || next === observed) return;
    remember(observed);
    observed = next;
    queue(next);
  });
  const beginInteraction = () => {
    clearTimeout(timer);
    interaction = serialized.value;
  };
  const endInteraction = (cancel = false) => {
    const before = interaction;
    interaction = null;
    if (cancel && serialized.value !== before) form.value = JSON.parse(before);
    const next = serialized.value;
    if (!cancel && before !== next) remember(before);
    observed = next;
    if (next !== saved.value) queue(next);
  };
  const undo = () => {
    if (!enabled.value || interaction || !history.value.length) return;
    const previous = history.value.at(-1);
    history.value = history.value.slice(0, -1);
    observed = previous;
    form.value = JSON.parse(previous);
    queue(previous);
  };
  onBeforeUnmount(() => clearTimeout(timer));
  return {
    saving,
    error,
    pending,
    conflict,
    reset,
    saveNow,
    beginInteraction,
    endInteraction,
    undo,
    canUndo: computed(() => history.value.length > 0),
  };
};
