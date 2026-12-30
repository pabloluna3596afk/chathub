import { flushPromises, mount, shallowMount } from '@vue/test-utils';
import Modal from 'dashboard/components/Modal.vue';
import UnsavedChangesGuard from 'dashboard/components-next/UnsavedChangesGuard.vue';
import CannedResponseDialog from '../CannedResponseDialog.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import CannedResponseFiles from '../CannedResponseFiles.vue';

const dispatch = vi.hoisted(() => vi.fn());
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAdmin', async () => {
  const { ref } = await import('vue');
  return { useAdmin: () => ({ isAdmin: ref(false) }) };
});
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: () => ({ value: [] }),
}));
vi.mock('dashboard/components/widgets/WootWriter/Editor.vue', () => ({
  default: { props: ['modelValue'], template: '<div />' },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: { value: { name: 'Local account' } } }),
}));
vi.mock('dashboard/composables/useTemplateBindings', () => ({
  useTemplateBindings: () => ({ bindings: { value: [] } }),
}));
vi.mock('../CannedResponseFiles.vue', () => ({
  default: { template: '<div />' },
}));

const reply = {
  id: 42,
  short_code: 'delivery',
  content: '**Hello {{ contact.name }}**',
  category: 'Shipping',
  visibility: 'personal',
  files: [{ signed_id: 'signed-guide', filename: 'guide.pdf' }],
};
const wrappers = [];
const confirmationStub = {
  emits: ['confirm', 'close'],
  data: () => ({ shown: false }),
  methods: {
    open() {
      this.shown = true;
    },
    close() {
      this.shown = false;
    },
  },
  template: `<div v-if="shown"><button data-test="keep" @click="$emit('close')" /><button data-test="discard" @click="$emit('confirm')" /></div>`,
};
const mountDialog = ({ withGuard = false, cannedResponse = reply } = {}) => {
  const wrapper = (withGuard ? mount : shallowMount)(CannedResponseDialog, {
    props: { cannedResponse, categories: ['Shipping'] },
    global: {
      stubs: withGuard
        ? {
            CannedResponsePreview: false,
            Modal: false,
            UnsavedChangesGuard: false,
            Dialog: confirmationStub,
            Button: false,
            ToolCategoryPicker: true,
            InsertVariableButton: true,
          }
        : {
            CannedResponsePreview: false,
            Modal: { template: '<div><slot /></div>' },
          },
    },
  });
  wrappers.push(wrapper);
  return wrapper;
};
afterEach(() => {
  wrappers.forEach(wrapper => wrapper.unmount());
  wrappers.length = 0;
});

describe('saved response dialog', () => {
  it('keeps variables, category, visibility and files when an agent edits a response', async () => {
    const wrapper = mountDialog();
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('updateCannedResponse', {
      id: 42,
      short_code: 'delivery',
      content: '**Hello {{ contact.name }}**',
      category: 'Shipping',
      visibility: 'personal',
      files: ['signed-guide'],
    });
    expect(wrapper.emitted('close')).toHaveLength(1);
    expect(wrapper.find('fieldset').exists()).toBe(false);
  });

  it('does not save while an inline image is uploading', async () => {
    const wrapper = mountDialog();
    wrapper
      .findComponent(WootMessageEditor)
      .vm.$emit('toggleImageUpload', true);
    await wrapper.find('form').trigger('submit');
    expect(dispatch).not.toHaveBeenCalledWith(
      'updateCannedResponse',
      expect.anything()
    );
  });

  it('keeps the dialog open after a failed request', async () => {
    const wrapper = mountDialog();
    await flushPromises();
    dispatch.mockRejectedValueOnce(new Error('Upload unavailable'));
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(wrapper.emitted('close')).toBeUndefined();
  });
});

describe.each(['create', 'edit'])('unsaved replies: %s', mode => {
  it.each(['close button', 'Escape', 'backdrop', 'cancel'])(
    'preserves all fields when cancelling %s, then allows discard',
    async exit => {
      const wrapper = mountDialog({
        withGuard: true,
        cannedResponse: mode === 'edit' ? reply : {},
      });
      await flushPromises();
      expect(wrapper.getComponent(Modal).props('show')).toBe(true);
      await wrapper.get('input[type="text"]').setValue('changed-reply');
      wrapper
        .getComponent(WootMessageEditor)
        .vm.$emit('update:modelValue', 'Draft text');
      await flushPromises();
      const dismiss = async () => {
        if (exit === 'close button')
          await wrapper.getComponent(Modal).get('button').trigger('click');
        if (exit === 'Escape')
          document.dispatchEvent(
            new KeyboardEvent('keydown', { code: 'Escape', bubbles: true })
          );
        if (exit === 'backdrop') {
          await wrapper.get('.modal-mask').trigger('mousedown');
          document.body.dispatchEvent(new MouseEvent('click'));
        }
        if (exit === 'cancel')
          await wrapper
            .findAll('button[type="button"]')
            .at(-1)
            .trigger('click');
        await flushPromises();
      };
      await dismiss();
      expect(wrapper.find('[data-test="keep"]').exists()).toBe(true);
      await wrapper.get('[data-test="keep"]').trigger('click');
      await flushPromises();
      expect(wrapper.find('.modal-mask').exists()).toBe(true);
      expect(wrapper.get('input[type="text"]').element.value).toBe(
        'changed-reply'
      );
      expect(wrapper.getComponent(WootMessageEditor).props('modelValue')).toBe(
        'Draft text'
      );
      expect(wrapper.emitted('close')).toBeUndefined();
      await dismiss();
      await wrapper.get('[data-test="discard"]').trigger('click');
      await flushPromises();
      expect(wrapper.emitted('close')).toHaveLength(1);
    }
  );

  it('does not warn after opening or undoing edits, including attachments', async () => {
    const wrapper = mountDialog({
      withGuard: true,
      cannedResponse: mode === 'edit' ? reply : {},
    });
    const guard = wrapper.getComponent(UnsavedChangesGuard);
    expect(guard.props('hasUnsavedChanges')).toBe(false);
    const code = mode === 'edit' ? reply.short_code : '';
    await wrapper.get('input[type="text"]').setValue('temporary');
    expect(guard.props('hasUnsavedChanges')).toBe(true);
    await wrapper.get('input[type="text"]').setValue(code);
    expect(guard.props('hasUnsavedChanges')).toBe(false);
    const files = wrapper.getComponent(CannedResponseFiles);
    files.vm.$emit('update:modelValue', [{ signed_id: 'new-file' }]);
    await flushPromises();
    expect(guard.props('hasUnsavedChanges')).toBe(true);
    files.vm.$emit('update:modelValue', mode === 'edit' ? reply.files : []);
    await flushPromises();
    expect(guard.props('hasUnsavedChanges')).toBe(false);
  });

  it('retains dirty fields on failed save and clears the warning on success', async () => {
    const wrapper = mountDialog({
      withGuard: true,
      cannedResponse: mode === 'edit' ? reply : {},
    });
    await flushPromises();
    await wrapper.get('input[type="text"]').setValue('retry-reply');
    wrapper
      .getComponent(WootMessageEditor)
      .vm.$emit('update:modelValue', 'Retry body');
    await flushPromises();
    dispatch.mockRejectedValueOnce(new Error('Save failed'));
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(wrapper.emitted('close')).toBeUndefined();
    expect(wrapper.get('input[type="text"]').element.value).toBe('retry-reply');
    expect(
      wrapper.getComponent(UnsavedChangesGuard).props('hasUnsavedChanges')
    ).toBe(true);
    await wrapper.get('form').trigger('submit');
    await flushPromises();
    expect(wrapper.emitted('close')).toHaveLength(1);
    expect(
      wrapper.getComponent(UnsavedChangesGuard).props('hasUnsavedChanges')
    ).toBe(false);
  });
});
