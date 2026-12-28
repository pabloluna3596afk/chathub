vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    currentAccount: {
      value: { calendar_timezone: 'America/Guayaquil', locale: 'en' },
    },
  }),
}));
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
  it('keeps a collapsible section without save actions and with bottom spacing', async () => {
    const wrapper = shallowMount(SectionCard, {
      props: { title: 'Details' },
      slots: { default: '<input />' },
      global: { stubs },
    });
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(wrapper.find('.pb-3\\.5').exists()).toBe(true);
    expect(wrapper.find('input').exists()).toBe(true);
    await wrapper.find('button').trigger('click');
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.find('button').attributes('aria-expanded')).toBe('false');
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
