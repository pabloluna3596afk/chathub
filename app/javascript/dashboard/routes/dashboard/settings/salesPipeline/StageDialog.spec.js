import { vi } from 'vitest';
vi.mock('dashboard/components-next/UnsavedChangesGuard.vue', () => ({
  default: {
    template: '<div />',
    methods: { requestLeave: () => Promise.resolve(true) },
  },
}));
import { mount } from '@vue/test-utils';
import { describe, expect, it } from 'vitest';
import StageDialog from './StageDialog.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const mountDialog = stage =>
  mount(StageDialog, {
    props: { stage },
    global: {
      stubs: {
        Dialog: {
          name: 'Dialog',
          props: ['disableConfirmButton'],
          emits: ['confirm'],
          template:
            '<div><slot/><button :disabled="disableConfirmButton" @click="$emit(\'confirm\')">Confirm</button></div>',
        },
        Input: {
          props: ['modelValue', 'label', 'type'],
          emits: ['update:modelValue'],
          template:
            '<input :aria-label="label" :value="modelValue" :type="type" @input="$emit(\'update:modelValue\', type === \'number\' ? Number($event.target.value) : $event.target.value)" />',
        },
        Checkbox: {
          props: ['modelValue'],
          emits: ['update:modelValue'],
          template:
            '<button aria-label="stale" @click="$emit(\'update:modelValue\', !modelValue)" />',
        },
        Button: {
          props: ['label', 'disabled'],
          emits: ['click'],
          template:
            '<button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
        },
      },
    },
  });

describe('sales pipeline stage dialog', () => {
  it('requires a name, exposes six named colors and sends a nullable stale threshold', async () => {
    const wrapper = mountDialog(null);
    const confirm = wrapper
      .findAll('button')
      .find(button => button.text() === 'Confirm');
    expect(confirm.attributes('disabled')).toBeDefined();
    await wrapper
      .find('input[aria-label="SALES_PIPELINE.SETTINGS.STAGE_FORM.NAME"]')
      .setValue('Lead');
    const colors = wrapper.findAll('[role="radio"]');
    expect(colors).toHaveLength(6);
    expect(colors.map(color => color.attributes('aria-label'))).toEqual([
      'SALES_PIPELINE.SETTINGS.COLORS.slate',
      'SALES_PIPELINE.SETTINGS.COLORS.blue',
      'SALES_PIPELINE.SETTINGS.COLORS.iris',
      'SALES_PIPELINE.SETTINGS.COLORS.amber',
      'SALES_PIPELINE.SETTINGS.COLORS.teal',
      'SALES_PIPELINE.SETTINGS.COLORS.ruby',
    ]);
    expect(wrapper.text()).toContain(
      'SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_HELP'
    );
    await confirm.trigger('click');
    expect(wrapper.emitted('save')[0][0]).toEqual({
      name: 'Lead',
      color: 'blue',
      stale_after_days: null,
    });
  });

  it('blocks names over forty characters and stale days outside one to ninety', async () => {
    const wrapper = mountDialog(null);
    const name = wrapper.find(
      'input[aria-label="SALES_PIPELINE.SETTINGS.STAGE_FORM.NAME"]'
    );
    await name.setValue('x'.repeat(41));
    expect(
      wrapper
        .findAll('button')
        .find(button => button.text() === 'Confirm')
        .attributes('disabled')
    ).toBeDefined();
    await name.setValue('Valid');
    await wrapper.get('button[aria-label="stale"]').trigger('click');
    const days = wrapper.find(
      'input[aria-label="SALES_PIPELINE.SETTINGS.STAGE_FORM.STALE_DAYS"]'
    );
    await days.setValue('91');
    expect(
      wrapper
        .findAll('button')
        .find(button => button.text() === 'Confirm')
        .attributes('disabled')
    ).toBeDefined();
  });
});
