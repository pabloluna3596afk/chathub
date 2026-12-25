import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import SupportTasksUsage from './SupportTasksUsage.vue';
import en from 'dashboard/i18n/locale/en/settings.json';
import es from 'dashboard/i18n/locale/es/settings.json';

const push = vi.hoisted(() => vi.fn());
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: name => ({ name }),
  }),
}));

const render = (props, locale = 'es') =>
  mount(SupportTasksUsage, {
    props,
    global: {
      plugins: [createI18n({ legacy: false, locale, messages: { en, es } })],
    },
  });
const limits = consumed => ({ consumed, totalCount: 500 });

describe('SupportTasksUsage', () => {
  beforeEach(() => push.mockReset());

  it('shows a loading bar while it waits', () => {
    const wrapper = render({ loading: true });
    expect(wrapper.find('[data-testid="support-usage-loading"]').exists()).toBe(
      true
    );
    expect(wrapper.find('[role="progressbar"]').exists()).toBe(false);
  });

  it('shows used of total, the bar and the renewal date', () => {
    const wrapper = render({
      limits: limits(250),
      periodEnd: '2027-01-01T00:00:00Z',
    });
    expect(wrapper.text()).toContain('250 usadas de 500');
    expect(
      wrapper.get('[role="progressbar"]').attributes('aria-valuenow')
    ).toBe('50');
    expect(wrapper.text()).toContain('Se renueva el');
    expect(wrapper.text()).not.toContain('Queda poco');
  });

  it('warns "Queda poco" from 80 %', () => {
    const wrapper = render({ limits: limits(400) });
    expect(wrapper.text()).toContain('Queda poco');
    expect(wrapper.find('[data-testid="support-usage-out"]').exists()).toBe(
      false
    );
  });

  it('says "Se acabó" at 100 % and offers Billing', async () => {
    const wrapper = render({ limits: limits(500) });
    expect(wrapper.get('[data-testid="support-usage-out"]').text()).toBe(
      'Se acabó'
    );
    const buy = wrapper.findAll('button').find(b => b.text() === 'Comprar más');
    await buy.trigger('click');
    expect(push).toHaveBeenCalledWith({ name: 'billing_settings_index' });
  });

  it('says unlimited without a bar', () => {
    const wrapper = render({ limits: limits(900), mode: 'unlimited' });
    expect(wrapper.text()).toContain('Ilimitadas');
    expect(wrapper.find('[role="progressbar"]').exists()).toBe(false);
    expect(wrapper.text()).not.toContain('Se acabó');
  });

  it('says not included and points to the plans', () => {
    const wrapper = render({ limits: limits(0), mode: 'not_included' });
    expect(wrapper.text()).toContain('No incluidas en tu plan');
    expect(wrapper.text()).toContain('Ver planes');
    expect(wrapper.text()).not.toContain('Se renueva');
  });

  it('speaks English too', () => {
    const wrapper = render({ limits: limits(500) }, 'en');
    expect(wrapper.text()).toContain('500 used of 500');
    expect(wrapper.text()).toContain('Used up');
    expect(wrapper.text()).toContain('Buy more');
  });
});
