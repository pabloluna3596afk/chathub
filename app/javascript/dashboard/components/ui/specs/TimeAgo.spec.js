import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { nextTick } from 'vue';
import TimeAgo from '../TimeAgo.vue';
import en from 'dashboard/i18n/locale/en/chatlist.json';
import es from 'dashboard/i18n/locale/es/chatlist.json';

const NOW = new Date('2026-12-27T05:00:00Z');
const timestamp = NOW.getTime() / 1000;
let wrappers;

const mountTime = (props = {}, locale = 'es') => {
  const wrapper = mount(TimeAgo, {
    props: {
      lastActivityTimestamp: timestamp - 60,
      createdAtTimestamp: timestamp - 120,
      ...props,
    },
    global: {
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
    },
  });
  wrappers.push(wrapper);
  return wrapper;
};

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(NOW);
  wrappers = [];
});

afterEach(() => {
  wrappers.forEach(wrapper => wrapper.unmount());
  vi.useRealTimers();
});

describe('TimeAgo escalation', () => {
  it.each([
    ['es', 'Espera 8 min', 'Escalada, espera 8 minutos'],
    ['en', 'Waiting 8 min', 'Escalated, waiting 8 minutes'],
  ])(
    'shows short waiting time and a full accessible label in %s',
    (locale, text, label) => {
      const wrapper = mountTime({ waitingSince: timestamp - 480 }, locale);
      expect(wrapper.text()).toBe(text);
      expect(wrapper.attributes('aria-label')).toBe(label);
      expect(wrapper.attributes('role')).toBe('timer');
      expect(wrapper.classes()).toContain('text-n-ruby-11');
      expect(wrapper.get('span').attributes('aria-hidden')).toBe('true');
      expect(wrapper.vm.tooltipText).toContain(label);
      expect(wrapper.vm.tooltipText).toContain(
        locale === 'es' ? 'Captain pasó' : 'Captain handed'
      );
    }
  );

  it('updates each minute even if the last activity is days old', async () => {
    const wrapper = mountTime({
      lastActivityTimestamp: timestamp - 864000,
      waitingSince: timestamp - 480,
    });
    await vi.advanceTimersByTimeAsync(60000);
    expect(wrapper.text()).toBe('Espera 9 min');
  });

  it('uses one shared timer for several rows and cleans it up', () => {
    const first = mountTime({ waitingSince: timestamp - 480 });
    const timerCount = vi.getTimerCount();
    const second = mountTime({ waitingSince: timestamp - 180 });
    expect(vi.getTimerCount()).toBe(timerCount);
    first.unmount();
    second.unmount();
    expect(vi.getTimerCount()).toBe(0);
  });

  it('refreshes on returning to the visible tab', async () => {
    const wrapper = mountTime({ waitingSince: timestamp - 480 });
    vi.setSystemTime(new Date(NOW.getTime() + 180000));
    document.dispatchEvent(new Event('visibilitychange'));
    await nextTick();
    expect(wrapper.text()).toBe('Espera 11 min');
  });

  it('responds to handoff changes, recycled rows and removal without reloading', async () => {
    const wrapper = mountTime({
      waitingSince: timestamp - 480,
    });
    await wrapper.setProps({
      waitingSince: timestamp - 180,
    });
    expect(wrapper.text()).toBe('Espera 3 min');
    await wrapper.setProps({ waitingSince: null });
    expect(wrapper.text()).toContain('•');
    expect(wrapper.attributes('aria-label')).toBeUndefined();
    expect(wrapper.classes()).not.toContain('text-n-ruby-11');
  });

  it('keeps the regular timestamp updating', async () => {
    const wrapper = mountTime();
    expect(wrapper.text()).toContain('1min');
    await vi.advanceTimersByTimeAsync(60000);
    expect(wrapper.text()).toContain('2min');
  });

  it('respects disabled automatic refresh', async () => {
    const wrapper = mountTime({
      waitingSince: timestamp - 480,
      isAutoRefreshEnabled: false,
    });
    await vi.advanceTimersByTimeAsync(60000);
    expect(wrapper.text()).toBe('Espera 8 min');
  });

  it.each([
    [0, 'Espera 0 min'],
    [30, 'Espera 0 min'],
    [3600, 'Espera 1 h'],
    [86400, 'Espera 1 d'],
  ])('formats %s seconds without growing the row', (seconds, expected) => {
    expect(mountTime({ waitingSince: timestamp - seconds }).text()).toBe(
      expected
    );
  });
});
