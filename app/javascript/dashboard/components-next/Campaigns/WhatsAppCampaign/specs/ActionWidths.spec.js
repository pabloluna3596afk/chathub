import { shallowMount } from '@vue/test-utils';
import SectionCard from '../SectionCard.vue';
import SchedulePopover from '../SchedulePopover.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const stubs = {
  Button: {
    props: ['label', 'intent'],
    template: '<button :data-intent="intent">{{ label }}</button>',
  },
};

describe('campaign action widths', () => {
  it('keeps section actions at natural width and aligned right in order', () => {
    const wrapper = shallowMount(SectionCard, {
      props: { title: 'Details', isDirty: true },
      global: { stubs },
    });
    const actions = wrapper.find('.justify-end.gap-2');

    expect(actions.exists()).toBe(true);
    expect(
      actions.findAll('button').map(button => button.attributes('data-intent'))
    ).toEqual(['secondary', 'primary']);
    expect(
      actions
        .findAll('button')
        .every(button => !button.classes().includes('w-full'))
    ).toBe(true);
  });

  it('keeps schedule actions at natural width and aligned right in order', () => {
    const wrapper = shallowMount(SchedulePopover, {
      props: { buttonLabel: 'Schedule', confirmLabel: 'Create' },
      global: {
        stubs: {
          ...stubs,
          Input: true,
          Popover: {
            template:
              '<div><slot /><slot name="content" :hide="() => {}" /></div>',
          },
        },
      },
    });
    const actions = wrapper.find('.justify-end.gap-2');

    expect(actions.exists()).toBe(true);
    expect(
      actions.findAll('button').map(button => button.attributes('data-intent'))
    ).toEqual(['secondary', 'primary']);
    expect(
      actions
        .findAll('button')
        .every(button => !button.classes().includes('w-full'))
    ).toBe(true);
  });
});
