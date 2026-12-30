import { flushPromises, mount } from '@vue/test-utils';
import { ref } from 'vue';
import LabelBulkDelete from '../LabelBulkDelete.vue';
import LabelsAPI from 'dashboard/api/labels';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import BulkSelectBar from 'dashboard/components-next/captain/assistant/BulkSelectBar.vue';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/api/labels', () => ({
  default: { getDeletionPreview: vi.fn() },
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const labels = [
  { id: 1, title: 'vip' },
  { id: 2, title: 'pending' },
];
const createWrapper = () => {
  const selected = ref(new Set([1, 2]));
  const wrapper = mount(LabelBulkDelete, {
    props: {
      items: labels,
      modelValue: selected.value,
      'onUpdate:modelValue': value => {
        selected.value = value;
        wrapper.setProps({ modelValue: value });
      },
    },
    global: {
      mocks: { $t: key => key },
      stubs: {
        Dialog: {
          name: 'Dialog',
          props: [
            'disableConfirmButton',
            'showConfirmButton',
            'isLoading',
            'cancelButtonLabel',
          ],
          methods: { open() {} },
          template: '<div><slot /></div>',
        },
      },
    },
  });
  return { wrapper, selected };
};

describe('label bulk deletion', () => {
  it('does not allow deletion when usage cannot be checked', async () => {
    LabelsAPI.getDeletionPreview.mockRejectedValue(new Error('offline'));
    const { wrapper } = createWrapper();
    await wrapper
      .getComponent(BulkSelectBar)
      .findAll('button')[0]
      .trigger('click');
    await flushPromises();
    expect(wrapper.getComponent(Dialog).props('disableConfirmButton')).toBe(
      true
    );
    expect(wrapper.get('[role="alert"]').text()).toContain('PREVIEW_ERROR');
    expect(wrapper.getComponent(Dialog).props('cancelButtonLabel')).toBe(
      'GENERAL.CLOSE'
    );
    expect(dispatch).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('names dependencies and retains only failed labels for a fresh confirmation', async () => {
    LabelsAPI.getDeletionPreview.mockResolvedValue({
      data: {
        labels,
        contacts: 1,
        conversations: 3,
        automations: [{ id: 4, name: 'VIP routing' }],
        macros: [{ id: 2, name: 'Closing' }],
      },
    });
    dispatch.mockResolvedValueOnce().mockRejectedValueOnce(new Error('failed'));
    const { wrapper, selected } = createWrapper();
    await wrapper
      .getComponent(BulkSelectBar)
      .findAll('button')[0]
      .trigger('click');
    await flushPromises();
    expect(LabelsAPI.getDeletionPreview).toHaveBeenCalledWith([1, 2]);
    expect(wrapper.text()).toContain('VIP routing');
    expect(wrapper.text()).toContain('Closing');
    expect(wrapper.text()).toContain('IRREVERSIBLE');
    expect(wrapper.getComponent(Dialog).props('cancelButtonLabel')).toBe(
      'DIALOG.BUTTONS.CANCEL'
    );
    wrapper.getComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(dispatch.mock.calls).toEqual([
      ['labels/delete', 1],
      ['labels/delete', 2],
    ]);
    expect([...selected.value]).toEqual([2]);
    expect(wrapper.get('[role="alert"]').text()).toContain('pending');
    expect(wrapper.get('[role="alert"]').text()).not.toContain('vip');
    expect(wrapper.getComponent(Dialog).props('showConfirmButton')).toBe(false);
    expect(wrapper.getComponent(Dialog).props('cancelButtonLabel')).toBe(
      'GENERAL.CLOSE'
    );
    expect(wrapper.emitted('deleted')).toHaveLength(1);
    wrapper.unmount();
  });

  it('offers Close after all labels have been deleted', async () => {
    LabelsAPI.getDeletionPreview.mockResolvedValue({
      data: {
        labels,
        contacts: 0,
        conversations: 0,
        automations: [],
        macros: [],
      },
    });
    dispatch.mockResolvedValue();
    const { wrapper, selected } = createWrapper();
    await wrapper
      .getComponent(BulkSelectBar)
      .findAll('button')[0]
      .trigger('click');
    await flushPromises();
    wrapper.getComponent(Dialog).vm.$emit('confirm');
    await flushPromises();
    expect(selected.value.size).toBe(0);
    expect(wrapper.get('[role="status"]').text()).toContain('SUCCESS');
    expect(wrapper.getComponent(Dialog).props('cancelButtonLabel')).toBe(
      'GENERAL.CLOSE'
    );
    expect(wrapper.getComponent(Dialog).props('showConfirmButton')).toBe(false);
    wrapper.unmount();
  });
});
