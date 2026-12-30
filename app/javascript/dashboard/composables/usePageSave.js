import {
  computed,
  inject,
  onUnmounted,
  provide,
  ref,
  shallowReactive,
  toValue,
  watch,
} from 'vue';

const PAGE_SAVE = Symbol('pageSave');
export const SAVE_BAR_TARGET = Symbol('saveBarTarget');

export function providePageSave() {
  const sections = shallowReactive(new Set());
  const saving = ref(false);
  const error = ref('');
  const hasChanges = computed(() =>
    [...sections].some(section => toValue(section.hasChanges))
  );
  watch(hasChanges, changed => {
    if (!changed) error.value = '';
  });
  const discard = () => {
    sections.forEach(section => {
      if (toValue(section.hasChanges)) section.discard();
    });
    error.value = '';
  };
  const save = async () => {
    if (saving.value) return;
    saving.value = true;
    error.value = '';
    const failed = [];
    try {
      await [...sections].reduce(async (previous, section) => {
        await previous;
        if (!toValue(section.hasChanges)) return;
        try {
          if ((await section.save()) === false)
            failed.push(toValue(section.label));
        } catch {
          failed.push(toValue(section.label));
        }
      }, Promise.resolve());
      error.value = failed.join(', ');
    } finally {
      saving.value = false;
    }
  };
  provide(PAGE_SAVE, sections);
  const register = section => {
    sections.add(section);
    onUnmounted(() => sections.delete(section));
    return true;
  };
  return { hasChanges, saving, error, save, discard, register };
}

export function usePageSaveSection(section) {
  const sections = inject(PAGE_SAVE, null);
  if (sections) {
    sections.add(section);
    onUnmounted(() => sections.delete(section));
  }
  return Boolean(sections);
}
