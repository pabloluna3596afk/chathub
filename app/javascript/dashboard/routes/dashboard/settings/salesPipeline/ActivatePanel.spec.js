import { mount } from '@vue/test-utils';
import { describe, expect, it, vi } from 'vitest';
import ActivatePanel from './ActivatePanel.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const mountPanel = inboxes =>
  mount(ActivatePanel, {
    props: { inboxes },
    global: {
      stubs: {
        Button: {
          props: ['label', 'disabled'],
          emits: ['click'],
          template:
            '<button :disabled="disabled" @click="$emit(\'click\')">{{ label }}</button>',
        },
        ComboBox: {
          name: 'ComboBox',
          props: ['modelValue', 'options', 'label'],
          emits: ['update:modelValue'],
          template:
            '<div :data-selected="modelValue.join(\',\')" :data-options="options.length" />',
        },
        Dialog: {
          name: 'Dialog',
          props: ['title', 'confirmButtonLabel'],
          emits: ['confirm'],
          setup(_, { expose }) {
            expose({ open: vi.fn(), close: vi.fn() });
            return {};
          },
          template:
            '<div><slot/><button @click="$emit(\'confirm\')">Confirm</button></div>',
        },
      },
    },
  });

describe('sales pipeline activation panel', () => {
  it('waits for confirmation and defaults only WhatsApp inboxes', async () => {
    const wrapper = mountPanel([
      { id: 12, name: 'WhatsApp', channel_type: 'Channel::Whatsapp' },
      { id: 14, name: 'Website', channel_type: 'Channel::WebWidget' },
    ]);
    await wrapper.findAll('button')[0].trigger('click');
    const combo = wrapper.getComponent({ name: 'ComboBox' });
    expect(combo.props('modelValue')).toEqual([12]);
    expect(wrapper.emitted('activate')).toBeUndefined();
    await wrapper.getComponent({ name: 'Dialog' }).vm.$emit('confirm');
    expect(wrapper.emitted('activate')).toEqual([[[12]]]);
  });

  it('allows manual setup with no selected inboxes', async () => {
    const wrapper = mountPanel([
      { id: 12, name: 'WhatsApp', channel_type: 'Channel::Whatsapp' },
    ]);
    await wrapper.findAll('button')[0].trigger('click');
    const combo = wrapper.getComponent({ name: 'ComboBox' });
    await combo.vm.$emit('update:modelValue', []);
    await wrapper.getComponent({ name: 'Dialog' }).vm.$emit('confirm');
    expect(wrapper.emitted('activate')).toEqual([[[]]]);
  });
});
