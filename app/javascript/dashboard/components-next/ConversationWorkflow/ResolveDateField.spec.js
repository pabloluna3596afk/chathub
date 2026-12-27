import { mount, flushPromises, DOMWrapper } from '@vue/test-utils';
import { ref } from 'vue';
import DateField from './ResolveDateField.vue';
import CalendarWeek from 'dashboard/components/ui/DatePicker/components/CalendarWeek.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(false),
}));
vi.mock('shared/composables/useLocale', () => ({
  useLocale: () => ({ resolvedLocale: ref('en') }),
}));
let wrapper;
afterEach(() => {
  wrapper?.unmount();
  document.body.innerHTML = '';
});

it('keeps the selected day when the datetime time changes', async () => {
  wrapper = mount(DateField, {
    attachTo: document.body,
    props: {
      id: 'visit',
      label: 'Visit',
      placeholder: 'Choose date',
      datetime: true,
      'onUpdate:modelValue': value => wrapper.setProps({ modelValue: value }),
    },
  });
  await wrapper.get('button').trigger('click');
  wrapper
    .findComponent(CalendarWeek)
    .vm.$emit('selectDate', new Date(2026, 11, 2));
  await flushPromises();
  await new DOMWrapper(document.body).get('input').setValue('12:30');
  expect(wrapper.emitted('update:modelValue').at(-1)).toEqual([
    '2026-12-02T12:30',
  ]);
});

it('does not invent a date when only the time is entered', async () => {
  wrapper = mount(DateField, {
    attachTo: document.body,
    props: {
      id: 'visit',
      label: 'Visit',
      placeholder: 'Choose date',
      datetime: true,
    },
  });
  await wrapper.get('button').trigger('click');
  await new DOMWrapper(document.body).get('input').setValue('12:30');
  expect(wrapper.emitted('update:modelValue')).toBeUndefined();
});
