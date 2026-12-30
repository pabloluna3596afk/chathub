import { getCurrentInstance } from 'vue';
import { useFormSave } from './useFormSave';

export function useOptionsFormSave({
  fields,
  method,
  label,
  errorMessage,
  afterSave,
}) {
  const vm = getCurrentInstance().proxy;
  return useFormSave({
    initiallyReady: false,
    read: () =>
      Object.fromEntries(fields.map(field => [field, vm[field] ?? null])),
    restore: saved => Object.assign(vm, saved),
    persist: () => vm[method](),
    afterSave,
    label: () => vm.$t(label),
    errorMessage: () => vm.$t(errorMessage),
  });
}
