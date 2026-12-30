import { mount } from '@vue/test-utils';
import { describe, expect, it, vi } from 'vitest';
import DeleteStageDialog from './DeleteStageDialog.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const mountDialog = stage =>
  mount(DeleteStageDialog, {
    props: {
      stage,
      stages: [
        stage,
        { id: 2, name: 'Other open', kind: 'open' },
        { id: 3, name: 'Won', kind: 'won' },
      ],
    },
    global: {
      stubs: {
        ComboBox: {
          name: 'ComboBox',
          props: ['modelValue', 'options', 'label'],
          emits: ['update:modelValue'],
          template:
            '<div><span>{{ options.map(item => item.label).join(",") }}</span><button @click="$emit(\'update:modelValue\', options[0]?.value)" /></div>',
        },
        Dialog: {
          name: 'Dialog',
          props: ['disableConfirmButton', 'description'],
          emits: ['confirm'],
          setup(_, { expose }) {
            expose({ open: vi.fn(), close: vi.fn() });
            return {};
          },
          template:
            '<div><p>{{ description }}</p><slot/><button :disabled="disableConfirmButton" @click="$emit(\'confirm\')">Confirm</button></div>',
        },
      },
    },
  });

describe('delete pipeline stage dialog', () => {
  it('requires a same-kind destination when opportunities exist', async () => {
    const wrapper = mountDialog({
      id: 1,
      name: 'Old',
      kind: 'open',
      opportunitiesCount: 3,
    });
    wrapper.vm.open(wrapper.props('stage'));
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Other open');
    expect(wrapper.text()).not.toContain('Won');
    expect(
      wrapper.findAll('button').at(-1).attributes('disabled')
    ).toBeDefined();
    await wrapper
      .getComponent({ name: 'ComboBox' })
      .find('button')
      .trigger('click');
    await wrapper.findAll('button').at(-1).trigger('click');
    expect(wrapper.emitted('delete')[0][0]).toBe(2);
  });

  it('allows deleting an empty stage without a move destination', async () => {
    const wrapper = mountDialog({
      id: 1,
      name: 'Empty',
      kind: 'open',
      opportunitiesCount: 0,
    });
    wrapper.vm.open(wrapper.props('stage'));
    await wrapper.findAll('button').at(-1).trigger('click');
    expect(wrapper.emitted('delete')).toEqual([[null]]);
    expect(wrapper.findComponent({ name: 'ComboBox' }).exists()).toBe(false);
  });
});
