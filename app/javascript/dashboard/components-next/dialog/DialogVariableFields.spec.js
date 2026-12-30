import { mount, flushPromises } from '@vue/test-utils';
import { h } from 'vue';
import { createStore } from 'vuex';
import { createI18n } from 'vue-i18n';
import Dialog from './Dialog.vue';
import TemplateVariableInput from '../variable/TemplateVariableInput.vue';
import { mockNativeDialog } from 'dashboard/helper/specs/mockNativeDialog';
import variables from 'dashboard/i18n/locale/en/variables.json';

beforeEach(mockNativeDialog);

it('closes and reopens fields whose picker menus teleport into the dialog', async () => {
  const wrapper = mount(Dialog, {
    attachTo: document.body,
    props: { title: 'Template data', bodyScroll: true },
    slots: {
      default: () =>
        [1, 2].map(id =>
          h(TemplateVariableInput, {
            key: id,
            bindings: [],
            label: `Data ${id}`,
          })
        ),
    },
    global: {
      plugins: [
        createStore({ getters: { getCurrentRole: () => 'agent' } }),
        createI18n({
          legacy: false,
          locale: 'en',
          messages: { en: variables },
          missingWarn: false,
          fallbackWarn: false,
        }),
      ],
      directives: { tooltip: () => {} },
    },
  });
  try {
    await wrapper.vm.open();
    await flushPromises();
    expect(
      document.querySelectorAll('dialog[open] [role=textbox]')
    ).toHaveLength(2);
    wrapper.vm.close();
    await flushPromises();
    await wrapper.vm.open();
    await flushPromises();
    expect(
      document.querySelectorAll('dialog[open] [role=textbox]')
    ).toHaveLength(2);
    wrapper.vm.close();
    await flushPromises();
    expect(document.querySelector('dialog[open]')).toBeNull();
  } finally {
    wrapper.unmount();
  }
});
