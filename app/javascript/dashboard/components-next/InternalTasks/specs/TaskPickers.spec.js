import { mount, shallowMount, flushPromises } from '@vue/test-utils';
import TaskAssignmentPicker from '../TaskAssignmentPicker.vue';
import TaskDueFields from '../TaskDueFields.vue';
import TaskStatusPicker from '../TaskStatusPicker.vue';
import MenuPopover from 'next/dropdown-menu/MenuPopover.vue';
import DateField from 'next/date-field/DateField.vue';
import TimeField from 'next/time-field/TimeField.vue';

describe('task shared pickers', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-29T04:55:00Z'));
  });

  afterEach(() => vi.useRealTimers());

  it('keeps people, teams and unassigned mutually exclusive', async () => {
    const wrapper = shallowMount(TaskAssignmentPicker, {
      props: {
        agents: [{ id: 9, name: 'Ana' }],
        teams: [{ id: 3, name: 'Support' }],
      },
      global: {
        config: {
          globalProperties: {
            $store: { getters: { getCurrentUser: { id: 9, name: 'Ana' } } },
          },
        },
      },
    });
    const menu = wrapper.findComponent(MenuPopover);
    expect(menu.props('menuSections')[0].items[0].value).toBe(9);
    expect(
      menu.props('menuSections').every(section => section.items.length > 0)
    ).toBe(true);
    expect(menu.props('menuSections').at(-1).items[0].action).toBe('none');
    menu.vm.$emit('action', { action: 'team', value: 3 });
    menu.vm.$emit('action', { action: 'person', value: 9 });
    menu.vm.$emit('action', { action: 'none' });
    expect(wrapper.emitted('update:modelValue')).toEqual([
      [{ assignedToId: null, teamId: 3 }],
      [{ assignedToId: 9, teamId: null }],
      [{ assignedToId: null, teamId: null }],
    ]);
    wrapper.unmount();
  });

  it('only offers self assignment when the server includes that person', () => {
    const wrapper = shallowMount(TaskAssignmentPicker, {
      global: {
        config: {
          globalProperties: {
            $store: { getters: { getCurrentUser: { id: 9 } } },
          },
        },
      },
    });
    expect(
      wrapper.findComponent(MenuPopover).props('menuSections')
    ).toHaveLength(1);
    wrapper.unmount();
  });

  it('uses account time for the shared date and time fields', async () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date('2026-12-28T12:00:00Z'));
    const wrapper = shallowMount(TaskDueFields, {
      props: { timezone: 'America/Guayaquil' },
    });
    wrapper
      .findComponent(DateField)
      .vm.$emit('update:modelValue', '2026-12-29');
    await wrapper.vm.$nextTick();
    wrapper.findComponent(TimeField).vm.$emit('update:modelValue', '15:30');
    const [value] = wrapper.emitted('update:modelValue').at(-1);
    vi.useRealTimers();
    expect(new Date(value).toISOString()).toBe('2026-12-29T20:30:00.000Z');
    wrapper.unmount();
  });

  it.each([
    ['America/Guayaquil', '2026-12-29', '00:01', '00:02'],
    ['America/Mexico_City', '2026-12-28', '23:01', '23:02'],
    ['Europe/Madrid', '2026-12-29', '06:01', '06:02'],
    ['Etc/UTC', '2026-12-29', '05:01', '05:02'],
  ])(
    'edits the same instant around midnight in %s',
    async (timezone, date, time, nextTime) => {
      const wrapper = shallowMount(TaskDueFields, {
        props: { timezone, modelValue: '2026-12-29T05:01:00Z' },
      });
      expect(wrapper.findComponent(DateField).props('modelValue')).toBe(date);
      expect(wrapper.findComponent(DateField).props('timezone')).toBe(timezone);
      expect(wrapper.findComponent(TimeField).props('modelValue')).toBe(time);
      wrapper.findComponent(TimeField).vm.$emit('update:modelValue', nextTime);
      const [value] = wrapper.emitted('update:modelValue').at(-1);
      expect(new Date(value).toISOString()).toBe('2026-12-29T05:02:00.000Z');
      wrapper.unmount();
    }
  );

  it.each([
    ['UTC', 'UTC'],
    ['Etc/UTC', 'UTC'],
    ['America/Guayaquil', 'Ecuador Time'],
  ])('shows a readable account zone for %s', (timezone, label) => {
    const wrapper = shallowMount(TaskDueFields, { props: { timezone } });
    expect(wrapper.get('p').text()).toBe(label);
    wrapper.unmount();
  });

  it('asks for a blocking reason before saving that state', async () => {
    const wrapper = mount(TaskStatusPicker, {
      attachTo: document.body,
      props: { task: { status: 'pending' } },
      global: {
        config: {
          globalProperties: {
            $store: { getters: { 'accounts/isRTL': false } },
          },
        },
      },
    });
    const trigger = wrapper.get('button');
    trigger.element.focus();
    await trigger.trigger('click');
    const menu = wrapper.findComponent(MenuPopover);
    menu.vm.$emit('action', { action: 'status', value: 'blocked' });
    await wrapper.vm.$nextTick();
    expect(wrapper.emitted('change')).toBeUndefined();
    menu.vm.$emit('action', { action: 'status', value: 'waiting_external' });
    expect(wrapper.emitted('change')).toEqual([
      [{ status: 'waiting_external' }],
    ]);
    await flushPromises();
    expect(document.activeElement).toBe(trigger.element);
    wrapper.unmount();
  });
  it('keeps a newly typed time when an earlier date save arrives', async () => {
    const wrapper = shallowMount(TaskDueFields, {
      props: {
        timezone: 'UTC',
        modelValue: '2030-01-15T09:00:00Z',
        preserveDraft: true,
      },
    });
    wrapper.findComponent(TimeField).vm.$emit('update:modelValue', '15:30');
    await wrapper.vm.$nextTick();
    await wrapper.setProps({ modelValue: '2030-01-16T09:00:00Z' });
    expect(wrapper.findComponent(TimeField).props('modelValue')).toBe('15:30');
    wrapper.unmount();
  });
});
