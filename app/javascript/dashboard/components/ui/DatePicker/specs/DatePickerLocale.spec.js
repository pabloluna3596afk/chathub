import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import DatePicker from '../DatePicker.vue';
import DatePickerButton from '../components/DatePickerButton.vue';
import CalendarMonth from '../components/CalendarMonth.vue';
import CalendarDateInput from '../components/CalendarDateInput.vue';
import CalendarWeekLabel from '../components/CalendarWeekLabel.vue';
import en from 'dashboard/i18n/locale/en/datePicker.json';
import es from 'dashboard/i18n/locale/es/datePicker.json';

describe('date picker app language with an English browser', () => {
  let wrapper;
  let i18n;

  beforeEach(() => {
    vi.spyOn(navigator, 'language', 'get').mockReturnValue('en-US');
    i18n = createI18n({
      legacy: false,
      locale: 'es',
      messages: { en, es },
    });
  });

  afterEach(() => {
    wrapper?.unmount();
    vi.restoreAllMocks();
  });

  it('reacts to the app language and preserves the selected dates and open event', async () => {
    wrapper = mount(DatePickerButton, {
      props: {
        selectedStartDate: new Date(2026, 9, 14),
        selectedEndDate: new Date(2026, 9, 20),
        selectedRange: 'last7days',
      },
      global: { plugins: [i18n] },
    });
    expect(wrapper.text()).toContain('14 oct - 20 oct 2026');
    i18n.global.locale.value = 'en';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Oct 14 - Oct 20, 2026');
    await wrapper.find('button').trigger('click');
    expect(wrapper.emitted('open')).toHaveLength(1);
    await wrapper.setProps({ selectedEndDate: new Date(2027, 0, 2) });
    expect(wrapper.text()).toContain('Oct 14, 2026 - Jan 2, 2027');
    i18n.global.locale.value = 'es';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('14 oct 2026 - 2 ene 2027');
  });

  it('localizes calendar months, weekdays, manual input and month navigation', async () => {
    wrapper = mount(DatePicker, {
      props: {
        dateRange: [new Date(2026, 9, 14), new Date(2026, 9, 20)],
        rangeType: 'monthToDate',
        referenceDate: new Date(2026, 9, 20),
      },
      global: { plugins: [i18n], directives: { 'on-clickaway': {} } },
    });
    expect(wrapper.find('button').text()).toContain('octubre');
    await wrapper.find('button').trigger('click');
    expect(wrapper.text()).toContain('octubre');
    expect(wrapper.find('input').element.value).toBe('14/10/2026');
    expect(wrapper.findComponent(CalendarWeekLabel).text()).toContain('lun');
    expect(wrapper.text()).not.toMatch(/October|November/);
    i18n.global.locale.value = 'en';
    await wrapper.vm.$nextTick();
    expect(wrapper.find('button').text()).toContain('October');
    expect(wrapper.find('input').element.value).toBe('10/14/2026');
    expect(wrapper.findComponent(CalendarWeekLabel).text()).toContain('Mon');
  });

  it.each([
    ['es', '20/10/2026'],
    ['en', '10/20/2026'],
    ['ar-EG', '20/10/2026'],
    ['th', '20/10/2026'],
  ])(
    'parses manual dates in the same app language %s',
    async (locale, input) => {
      i18n.global.locale.value = locale;
      wrapper = mount(CalendarDateInput, {
        props: { dateValue: new Date(2026, 9, 14) },
        global: { plugins: [i18n] },
      });
      const dateInput = wrapper.get('input');
      expect(dateInput.element.value).toBe(input.replace('20', '14'));
      await dateInput.setValue(input);
      await dateInput.trigger('blur');
      expect(wrapper.emitted('update')[0]).toEqual([new Date(2026, 9, 20)]);
    }
  );

  it('applies a typed date without Enter and keeps invalid input visible', async () => {
    wrapper = mount(DatePicker, {
      props: {
        dateRange: [new Date(2026, 9, 14), new Date(2026, 9, 20)],
        rangeType: 'custom',
      },
      global: { plugins: [i18n], directives: { 'on-clickaway': {} } },
    });
    await wrapper.find('button').trigger('click');
    await wrapper.findAll('input')[0].setValue('12/10/2026');
    await wrapper.findComponent({ name: 'CalendarFooter' }).vm.$emit('change');
    await wrapper.vm.$nextTick();
    expect(wrapper.emitted('dateRangeChanged')[0][0][0]).toEqual(
      new Date(2026, 9, 12)
    );

    await wrapper.find('button').trigger('click');
    await wrapper.findAll('input')[1].setValue('invalid');
    await wrapper.findComponent({ name: 'CalendarFooter' }).vm.$emit('change');
    await wrapper.vm.$nextTick();
    expect(wrapper.emitted('dateRangeChanged')).toHaveLength(1);
    expect(wrapper.findAll('input')[1].element.value).toBe('invalid');
    expect(wrapper.find('[role="alert"]').text()).toContain('fecha válida');
  });

  it('reacts to language changes in the month chooser', async () => {
    wrapper = mount(CalendarMonth, {
      props: {
        startCurrentDate: new Date(2026, 9, 14),
        endCurrentDate: new Date(2026, 10, 20),
      },
      global: { plugins: [i18n] },
    });
    expect(wrapper.text()).toContain('ene');
    expect(wrapper.text()).not.toContain('Jan');
    i18n.global.locale.value = 'en';
    await wrapper.vm.$nextTick();
    expect(wrapper.text()).toContain('Jan');
  });
});
