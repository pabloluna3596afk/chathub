import { shallowMount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import BusinessDay from '../BusinessDay.vue';
import NextSelect from 'dashboard/components-next/select/Select.vue';
import enReport from 'dashboard/i18n/locale/en/report.json';
import esReport from 'dashboard/i18n/locale/es/report.json';
import enSettings from 'dashboard/i18n/locale/en/settings.json';
import esSettings from 'dashboard/i18n/locale/es/settings.json';
import enInbox from 'dashboard/i18n/locale/en/inboxMgmt.json';
import esInbox from 'dashboard/i18n/locale/es/inboxMgmt.json';

describe('working day localized labels', () => {
  it.each([
    ['en', 'Monday', 'Starts', 'Ends'],
    ['es', 'Lunes', 'Inicio', 'Fin'],
  ])('uses translated day and time labels in %s', (locale, day, start, end) => {
    const wrapper = shallowMount(BusinessDay, {
      props: {
        dayName: 'Monday',
        timeSlot: { day: 1, from: '09:00 AM', to: '05:00 PM', valid: true },
      },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale,
            messages: {
              en: { ...enReport, ...enSettings, ...enInbox },
              es: { ...esReport, ...esSettings, ...esInbox },
            },
          }),
        ],
      },
    });
    expect(wrapper.text()).toContain(day);
    const controls = wrapper.findAllComponents(NextSelect);
    expect(controls[0].props('ariaLabel')).toBe(`${day}: ${start}`);
    expect(controls[1].props('ariaLabel')).toBe(`${day}: ${end}`);
  });
});
