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
const limits = consumed => ({
  consumed,
  totalCount: 500,
  currentAvailable: Math.max(0, 500 - consumed),
});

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

  it.each(['es', 'en'])(
    'keeps the plan meter without an exhaustion warning with extras (%s)',
    locale => {
      const wrapper = render(
        {
          limits: {
            ...limits(500),
            currentAvailable: 250,
            extraAvailable: 250,
          },
        },
        locale
      );
      expect(wrapper.find('[role="alert"]').exists()).toBe(false);
      expect(wrapper.find('[data-testid="support-usage-low"]').exists()).toBe(
        false
      );
      expect(wrapper.find('button').exists()).toBe(false);
      expect(
        wrapper.get('[role="progressbar"]').attributes('aria-valuenow')
      ).toBe('100');
      expect(wrapper.get('[role="progressbar"] div').classes()).toContain(
        'bg-n-blue-9'
      );
      wrapper.unmount();
    }
  );

  it('does not say "not included" while the limits have not arrived', () => {
    const wrapper = render({ limits: null, mode: 'included' });
    expect(wrapper.text()).not.toContain('No incluidas');
    expect(wrapper.text()).not.toContain('Ver planes');
    expect(wrapper.find('[role="progressbar"]').exists()).toBe(false);
  });

  it('shows the spend already added up while the limits have not arrived', () => {
    const wrapper = render({ limits: null, spentTotal: 412 });
    expect(wrapper.text()).toContain('412 usadas este mes');
    expect(wrapper.text()).not.toContain('No incluidas');
  });

  it('shows only the spent figure when there is no total', () => {
    const wrapper = render({ limits: { consumed: 12, totalCount: 0 } });
    expect(wrapper.text()).toContain('12 usadas');
    expect(wrapper.text()).not.toContain('No incluidas');
  });

  it('paints the bar blue, amber from 80 % and red when it is used up', () => {
    expect(
      render({ limits: limits(10) })
        .get('[role="progressbar"] div')
        .classes()
    ).toContain('bg-n-blue-9');
    expect(
      render({ limits: limits(400) })
        .get('[role="progressbar"] div')
        .classes()
    ).toContain('bg-n-amber-9');
    expect(
      render({ limits: limits(500) })
        .get('[role="progressbar"] div')
        .classes()
    ).toContain('bg-n-ruby-9');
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
