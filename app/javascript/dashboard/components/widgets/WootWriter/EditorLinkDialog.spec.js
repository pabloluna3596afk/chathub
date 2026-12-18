import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import EditorLinkDialog from './EditorLinkDialog.vue';
import es from 'dashboard/i18n/locale/es/cannedMgmt.json';

it('handles Escape within the link dialog and renders Spanish controls', async () => {
  const showModal = vi.fn();
  HTMLDialogElement.prototype.showModal = showModal;
  const outerKeydown = vi.fn();
  document.addEventListener('keydown', outerKeydown);
  const wrapper = mount(EditorLinkDialog, {
    attachTo: document.body,
    global: {
      plugins: [createI18n({ legacy: false, locale: 'es', messages: { es } })],
    },
  });
  const dialog = document.querySelector('dialog');
  expect(showModal).toHaveBeenCalledOnce();
  expect(dialog.textContent).toContain('Añadir enlace');
  expect(dialog.textContent).toContain('Cancelar');
  const invalid = new Event('invalid', { cancelable: true });
  dialog.querySelector('input').dispatchEvent(invalid);
  await wrapper.vm.$nextTick();
  expect(invalid.defaultPrevented).toBe(true);
  expect(dialog.textContent).toContain('Escribe una dirección completa');
  const event = new KeyboardEvent('keydown', {
    key: 'Escape',
    code: 'Escape',
    bubbles: true,
    cancelable: true,
  });
  dialog.dispatchEvent(event);
  expect(event.defaultPrevented).toBe(true);
  expect(outerKeydown).not.toHaveBeenCalled();
  expect(wrapper.emitted('close')).toHaveLength(1);
  wrapper.unmount();
  document.removeEventListener('keydown', outerKeydown);
});
