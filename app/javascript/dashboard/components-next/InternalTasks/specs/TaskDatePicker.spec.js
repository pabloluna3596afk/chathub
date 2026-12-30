import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import TaskDatePicker from '../TaskDatePicker.vue';

it('focuses the date form and returns to the cell with Escape', async () => {
  const wrapper = mount(TaskDatePicker, {
    attachTo: document.body,
    props: { label: 'Due', timezone: 'UTC' },
    global: {
      plugins: [
        createI18n({
          legacy: false,
          locale: 'en',
          messages: {
            en: {
              INTERNAL_TASKS: {
                EDITOR: {
                  TODAY: 'Today',
                  TOMORROW: 'Tomorrow',
                  NEXT_WEEK: 'Next week',
                  CHOOSE_DATE: 'Choose date',
                },
                FORM: { DATE: 'Date', TIME: 'Time' },
              },
            },
          },
        }),
      ],
    },
  });
  try {
    const trigger = wrapper.get('button');
    await trigger.trigger('click');
    const choose = [
      ...document.querySelectorAll('[data-menu-popover] button'),
    ].find(button => button.textContent.trim() === 'Choose date');
    choose.click();
    await flushPromises();
    const date = document.querySelector(
      '[data-menu-popover] button[aria-haspopup="dialog"]'
    );
    expect(document.activeElement).toBe(date);
    date.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );
    await flushPromises();
    expect(document.querySelector('[data-menu-popover]')).toBeNull();
    expect(document.activeElement).toBe(trigger.element);
  } finally {
    wrapper.unmount();
  }
});
