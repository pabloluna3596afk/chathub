import { computed, ref, toValue, watch } from 'vue';
import { usePageSaveSection } from './usePageSave';

export function useFormSave({
  read,
  restore,
  persist,
  errorMessage,
  label,
  page,
  initiallyReady = true,
  afterSave,
}) {
  const snapshot = () => JSON.stringify(read());
  const comparable = value =>
    JSON.stringify(value, (_key, field) =>
      field === null || field === '' ? undefined : field
    );
  const baseline = ref(initiallyReady ? snapshot() : null);
  const saving = ref(false);
  const error = ref('');
  const ready = ref(initiallyReady);
  const hasChanges = computed(
    () =>
      ready.value &&
      comparable(read()) !== comparable(JSON.parse(baseline.value))
  );
  watch(hasChanges, changed => {
    if (!changed) error.value = '';
  });
  const accept = () => {
    ready.value = true;
    baseline.value = snapshot();
    error.value = '';
  };
  const discard = () => {
    if (!ready.value) return;
    const saved = JSON.parse(baseline.value);
    if (saved && !Array.isArray(saved) && typeof saved === 'object') {
      Object.keys(read()).forEach(key => {
        if (!Object.hasOwn(saved, key)) saved[key] = undefined;
      });
    }
    restore(saved);
    error.value = '';
  };
  const save = async () => {
    if (saving.value) return false;
    const submitted = snapshot();
    saving.value = true;
    error.value = '';
    try {
      const result = await persist();
      if (result === null) return null;
      if (result === false) {
        error.value = toValue(errorMessage);
        return false;
      }
      baseline.value = submitted;
      if (afterSave) await afterSave();
      return true;
    } catch (cause) {
      error.value = cause?.response?.data?.message || toValue(errorMessage);
      return false;
    } finally {
      saving.value = false;
    }
  };
  const section = {
    hasChanges,
    save,
    discard,
    label: label || errorMessage,
  };
  const managed = page ? page.register(section) : usePageSaveSection(section);
  return { hasChanges, saving, error, accept, discard, save, managed };
}
