import { computed, defineComponent, h } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import Dialog from './Dialog.vue';
import DialogFormFooter from './DialogFormFooter.vue';
import ConnectInboxForm from '../captain/pageComponents/inbox/ConnectInboxForm.vue';
import ComboBox from '../combobox/ComboBox.vue';

vi.mock('dashboard/components-next/TeleportWithDirection.vue', () => ({
  default: { template: '<div><slot /></div>' },
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: key =>
    computed(
      () =>
        ({
          'captainInboxes/getUIFlags': {},
          'captainInboxes/getRecords': [],
          'inboxes/getInboxes': [{ id: 3, name: 'Free' }],
        })[key]
    ),
}));

const stubs = { OnClickOutside: { template: '<div><slot /></div>' } };

const openDialog = async content => {
  const wrapper = mount(
    defineComponent({
      setup: () => () =>
        h(
          Dialog,
          { showCancelButton: false, showConfirmButton: false },
          { default: () => content, footer: () => null }
        ),
    }),
    { attachTo: document.body, global: { stubs } }
  );
  const dialog = wrapper.findComponent(Dialog);
  dialog.find('dialog').element.showModal = vi.fn();
  dialog.find('dialog').element.close = vi.fn();
  await dialog.vm.open();
  await flushPromises();
  return { wrapper, dialog };
};

describe('DialogFormFooter', () => {
  it('moves the buttons into the fixed dialog footer and still submits the form', async () => {
    const onSubmit = vi.fn();
    const Form = defineComponent({
      setup: () => () =>
        h(
          'form',
          {
            id: 'f1',
            onSubmit: e => {
              e.preventDefault();
              onSubmit();
            },
          },
          [
            h(DialogFormFooter, null, () => [
              h('button', { type: 'button', 'data-t': 'cancel' }, 'Cancel'),
              h(
                'button',
                { type: 'submit', form: 'f1', 'data-t': 'ok' },
                'Save'
              ),
            ]),
          ]
        ),
    });
    const { wrapper, dialog } = await openDialog(h(Form));
    expect(dialog.find('form#f1').find('[data-t="ok"]').exists()).toBe(false);
    const ok = dialog.get('[data-t="ok"]');
    expect(ok.element.parentElement.className).toContain('justify-end');
    ok.element.click();
    expect(onSubmit).toHaveBeenCalledOnce();
    wrapper.unmount();
  });

  it('submits the connect-inbox form from the dialog footer', async () => {
    const { wrapper, dialog } = await openDialog(
      h(ConnectInboxForm, { assistantId: 7 })
    );
    dialog.findComponent(ComboBox).vm.$emit('update:modelValue', 3);
    await flushPromises();
    const form = dialog.findComponent(ConnectInboxForm);
    expect(form.find('button[type="submit"]').exists()).toBe(false);
    dialog.get('button[type="submit"]').element.click();
    await flushPromises();
    expect(form.emitted('submit')[0][0]).toEqual({
      inboxId: 3,
      assistantId: 7,
    });
    wrapper.unmount();
  });

  it('renders in place outside a dialog', () => {
    const wrapper = mount(DialogFormFooter, {
      slots: { default: '<button>Save</button>' },
    });
    expect(wrapper.find('div').classes()).toContain('justify-end');
  });
});
