import { flushPromises, shallowMount } from '@vue/test-utils';
import CannedResponseDialog from '../CannedResponseDialog.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';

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
  default: { template: '<div />' },
}));
vi.mock('../CannedResponsePreview.vue', () => ({
  default: { template: '<div />' },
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
const mountDialog = () =>
  shallowMount(CannedResponseDialog, {
    props: { cannedResponse: reply, categories: ['Shipping'] },
    global: { stubs: { Modal: { template: '<div><slot /></div>' } } },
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
