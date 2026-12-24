import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import general from 'dashboard/i18n/locale/en/general.json';
import StepProgress from '../StepProgress.vue';

const DONE = general.GENERAL.ACCESSIBILITY.STEP_DONE;
const mountSteps = current =>
  mount(StepProgress, {
    props: { steps: ['Channel', 'Inbox', 'Agents', 'Ready'], current },
    global: {
      plugins: [
        createI18n({ legacy: false, locale: 'en', messages: { en: general } }),
      ],
    },
  });
const moving = wrapper =>
  wrapper
    .findAll('li')
    .map(item => item.html().includes('animate-[step-done'))
    .flatMap((isMoving, index) => (isMoving ? [index + 1] : []));

describe('StepProgress', () => {
  it('tells done, current and pending steps apart', () => {
    const items = mountSteps(3).findAll('ol > li');
    expect(items.map(item => item.text().includes(DONE))).toEqual([
      true,
      true,
      false,
      false,
    ]);
    expect(items.map(item => item.attributes('aria-current'))).toEqual([
      undefined,
      undefined,
      'step',
      undefined,
    ]);
    expect(items[0].text()).not.toContain('1');
    expect(items[2].text()).toContain('3');
    expect(items[3].text()).toContain('4');
  });

  it('keeps only the current name visible on phones', () => {
    const hidden = mountSteps(2)
      .findAll('li')
      .map(item => item.html().includes('max-sm:sr-only'));
    expect(hidden).toEqual([true, false, true, true]);
  });

  it('moves only the step just completed, and nothing when going back', async () => {
    const wrapper = mountSteps(2);
    expect(moving(wrapper)).toEqual([1]);
    await wrapper.setProps({ current: 3 });
    expect(moving(wrapper)).toEqual([2]);
    await wrapper.setProps({ current: 2 });
    expect(moving(wrapper)).toEqual([]);
  });
});
