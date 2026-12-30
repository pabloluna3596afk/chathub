import { vi } from 'vitest';
vi.mock('dashboard/components-next/UnsavedChangesGuard.vue', () => ({
  default: {
    template: '<div />',
    methods: { requestLeave: () => Promise.resolve(true) },
  },
}));
import { mount } from '@vue/test-utils';
import { describe, expect, it } from 'vitest';
import LostReasonDialog from './LostReasonDialog.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

describe('sales pipeline lost reason dialog', () => {
  it('accepts sixty trimmed characters and rejects sixty-one', async () => {
    const wrapper = mount(LostReasonDialog, {
      global: {
        stubs: {
          Button: {
            props: ['label', 'disabled'],
            emits: ['click'],
            template:
              '<button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
          },
          Dialog: {
            props: ['disableConfirmButton'],
            emits: ['confirm'],
            setup(_, { expose }) {
              expose({ open: vi.fn(), close: vi.fn() });
              return {};
            },
            template:
              '<div><slot/><button :disabled="disableConfirmButton" @click="$emit(\'confirm\')">Confirm</button></div>',
          },
          Input: {
            props: ['modelValue', 'label'],
            emits: ['update:modelValue'],
            template:
              '<input :aria-label="label" :value="modelValue" @input="$emit(\'update:modelValue\', $event.target.value)" />',
          },
        },
      },
    });

    const input = wrapper.find('input');
    await input.setValue('x'.repeat(60));
    await wrapper.findAll('button').at(-1).trigger('click');
    expect(wrapper.emitted('save')).toEqual([['x'.repeat(60)]]);

    await input.setValue('x'.repeat(61));
    expect(
      wrapper.findAll('button').at(-1).attributes('disabled')
    ).toBeDefined();
    await wrapper.findAll('button').at(-1).trigger('click');
    expect(wrapper.emitted('save')).toHaveLength(1);
  });
});
