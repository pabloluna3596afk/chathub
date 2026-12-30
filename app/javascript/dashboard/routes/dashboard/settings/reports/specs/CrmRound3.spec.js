import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { shallowMount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { nextTick, ref } from 'vue';
import SLAReports from '../SLAReports.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import esSettings from 'dashboard/i18n/locale/es/settings.json';
import enSettings from 'dashboard/i18n/locale/en/settings.json';
import esMacros from 'dashboard/i18n/locale/es/macros.json';
import esTeams from 'dashboard/i18n/locale/es/teamsSettings.json';
import esCampaign from 'dashboard/i18n/locale/es/campaign.json';
import esTemplates from 'dashboard/i18n/locale/es/whatsappTemplateMgmt.json';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const source = file =>
  readFileSync(resolve('app/javascript/dashboard', file), 'utf8');

describe('CRM round 3 regressions', () => {
  it('CRM-31 shows the existing paywall without requesting SLA data when unavailable', async () => {
    const dispatch = vi.fn().mockResolvedValue();
    const wrapper = shallowMount(SLAReports, {
      global: {
        mocks: {
          $t: key => key,
          $store: {
            dispatch,
            getters: {
              'slaReports/getAll': [],
              'slaReports/getMetrics': {},
              'slaReports/getMeta': {},
              'slaReports/getUIFlags': {},
              'accounts/isFeatureEnabledonAccount': () => false,
              'accounts/getAccount': () => ({ id: 1 }),
              getCurrentAccountId: 1,
              getCurrentUser: { type: 'User' },
              'globalConfig/isOnChatwootCloud': false,
            },
          },
        },
      },
    });
    await flushPromises();
    expect(
      wrapper.findComponent({ name: 'SLAPaywallEnterprise' }).exists()
    ).toBe(true);
    expect(wrapper.findComponent({ name: 'SLAMetrics' }).exists()).toBe(false);
    expect(dispatch.mock.calls.flat()).not.toContain('slaReports/get');
    expect(dispatch.mock.calls.flat()).not.toContain('sla/get');
    wrapper.unmount();
  });

  it('CRM-31 waits for the account before deciding, then loads the report', async () => {
    const account = ref({});
    const dispatch = vi.fn().mockResolvedValue();
    const getters = {
      'slaReports/getAll': [],
      'slaReports/getMetrics': {},
      'slaReports/getMeta': {},
      'slaReports/getUIFlags': {},
      'accounts/isFeatureEnabledonAccount': () => !!account.value.id,
      'accounts/getAccount': () => account.value,
      getCurrentAccountId: 1,
      getCurrentUser: { type: 'User' },
      'globalConfig/isOnChatwootCloud': false,
    };
    const wrapper = shallowMount(SLAReports, {
      global: { mocks: { $t: key => key, $store: { dispatch, getters } } },
    });
    expect(
      wrapper.findComponent({ name: 'SLAPaywallEnterprise' }).exists()
    ).toBe(false);
    expect(dispatch).not.toHaveBeenCalled();
    account.value = { id: 1 };
    await flushPromises();
    expect(dispatch.mock.calls.flat()).toEqual(
      expect.arrayContaining(['sla/get', 'slaReports/get'])
    );
    expect(wrapper.findComponent({ name: 'SLATable' }).exists()).toBe(true);
    wrapper.unmount();
  });

  it('CRM-32 gives the stacked inbox form an explicit available width', () => {
    const settings = source('routes/dashboard/settings/inbox/Settings.vue');
    expect(settings).toMatch(
      /class="[^"]*flex-1 flex flex-col[^"]*w-full[^"]*min-w-0/
    );
  });

  it.each([
    ['access', null, 'SLA_REPORTS.ACCESS_DENIED'],
    [null, 'load', 'REPORT.DATA_FETCHING_FAILED'],
    [null, null, ''],
  ])(
    'CRM-31 distinguishes rejected requests from valid empty results (%s, %s)',
    async (reportsError, metricsError, message) => {
      const wrapper = shallowMount(SLAReports, {
        global: {
          mocks: {
            $t: key => key,
            $store: {
              dispatch: vi.fn().mockResolvedValue(),
              getters: {
                'slaReports/getAll': [],
                'slaReports/getMetrics': {
                  hitRate: '0%',
                  numberOfSLAMisses: 0,
                  numberOfConversations: 0,
                },
                'slaReports/getMeta': { count: 0, currentPage: 1 },
                'slaReports/getUIFlags': { reportsError, metricsError },
                'accounts/isFeatureEnabledonAccount': () => true,
                'accounts/getAccount': () => ({ id: 1 }),
                getCurrentAccountId: 1,
                getCurrentUser: { type: 'User' },
                'globalConfig/isOnChatwootCloud': false,
              },
            },
          },
        },
      });
      await flushPromises();
      expect(wrapper.vm.fetchError).toBe(message);
      expect(wrapper.findComponent({ name: 'Banner' }).exists()).toBe(
        Boolean(message)
      );
      expect(wrapper.findComponent({ name: 'SLAMetrics' }).exists()).toBe(
        !message
      );
      expect(wrapper.findComponent({ name: 'SLATable' }).exists()).toBe(
        !message
      );
      expect(
        wrapper.findComponent({ name: 'SLAPaywallEnterprise' }).exists()
      ).toBe(false);
      wrapper.unmount();
    }
  );

  it('CRM-33 guards both leaving and switching macros with the shared dialog', () => {
    const editor = source('routes/dashboard/settings/macros/MacroEditor.vue');
    expect(editor).toContain('<UnsavedChangesGuard');
    const guard = source('components-next/UnsavedChangesGuard.vue');
    expect(guard).toContain('props.allowNavigation(to) || requestLeave()');
    expect(guard).toContain('onBeforeRouteLeave(guardNavigation)');
    expect(guard).toContain('onBeforeRouteUpdate(guardNavigation)');
    expect(guard).toContain('<Dialog');
  });

  it('CRM-34 translates every customization key available in English', () => {
    const en = enSettings.PROFILE_SETTINGS.FORM.INTERFACE_SECTION;
    const es = esSettings.PROFILE_SETTINGS.FORM.INTERFACE_SECTION;
    expect(es.TITLE).toBe('Interfaz');
    expect(es.CHAT_CANVAS.COLOR_TITLE).toBe('Color de fondo');
    Object.keys(en.CHAT_CANVAS.OPTIONS).forEach(key => {
      expect(es.CHAT_CANVAS.OPTIONS[key]?.DESCRIPTION).toBeTruthy();
      expect(es.CHAT_CANVAS.OPTIONS[key]?.DESCRIPTION).not.toBe(
        en.CHAT_CANVAS.OPTIONS[key].DESCRIPTION
      );
    });
  });

  it('CRM-36 keeps reset textareas out of the global raised field surface', () => {
    const base = source('assets/scss/_base.scss');
    const selector = base.match(/\/\/ Textarea\s+([^{]+)\{/)[1].trim();
    const field = document.createElement('textarea');
    field.className = 'reset-base';
    expect(field.matches(selector)).toBe(false);
  });

  it('CRM-37 preserves the flex layout of the desktop CSAT empty state', () => {
    const table = source(
      'routes/dashboard/settings/reports/components/CsatTable.vue'
    );
    expect(table).not.toMatch(
      /<CsatEmptyState\s+v-else\s+class="hidden md:block"/
    );
    expect(table).toMatch(/<CsatEmptyState\s+v-else\s+class="hidden md:flex"/);
  });

  it('CRM-38 uses tú in macro, campaign and team form copy', () => {
    const texts = JSON.stringify([esMacros, esCampaign, esTeams]);
    expect(texts).not.toContain('Esta macro será privada para usted');
    expect(texts).not.toContain('Introduzca un nombre para su macro');
    expect(texts).not.toContain('Por favor escriba');
    expect(texts).not.toContain(
      'Añada un título y una descripción a su nuevo equipo'
    );
  });

  it('CRM-39 recalculates an auto-height title when its width changes', async () => {
    let resize;
    const disconnect = vi.fn();
    vi.stubGlobal(
      'ResizeObserver',
      class {
        constructor(callback) {
          resize = callback;
        }

        observe = vi.fn();

        unobserve = vi.fn();

        disconnect = disconnect;
      }
    );
    const wrapper = shallowMount(TextArea, {
      props: { modelValue: 'Cómo reservar una cita', autoHeight: true },
      global: {
        plugins: [createI18n({ legacy: false, locale: 'es', messages: {} })],
      },
    });
    const field = wrapper.find('textarea').element;
    Object.defineProperty(field, 'scrollHeight', {
      configurable: true,
      value: 64,
    });
    await nextTick();
    expect(field.style.height).toBe('64px');
    Object.defineProperty(field, 'scrollHeight', {
      configurable: true,
      value: 96,
    });
    expect(resize).toBeTypeOf('function');
    resize([{ target: field, contentRect: { width: 200, height: 64 } }]);
    await nextTick();
    expect(field.style.height).toBe('96px');
    wrapper.unmount();
    expect(disconnect).toHaveBeenCalled();
    vi.unstubAllGlobals();
  });

  it('CRM-40 names inbox actions with their inbox and avoids nested buttons in links', () => {
    const index = source('routes/dashboard/settings/inbox/Index.vue').replace(
      /\s+/g,
      ' '
    );
    // The shared table names the actions menu of each row; see ListActions.spec.js.
    expect(index).toContain(':row-actions="getInboxActions"');
    const settingsLink = index
      .match(/<router-link[\s\S]*?<\/router-link>/g)
      ?.find(link => link.includes('settings_inbox_show'));
    expect(settingsLink || '').not.toContain('<Button');
  });

  it('keeps template mode labels short and examples in their help', () => {
    const form = esTemplates.WHATSAPP_TEMPLATE_MGMT.FORM;
    expect(form.VARIABLES_NAMED).toBe('Con nombre');
    expect(form.VARIABLES_POSITIONAL).toBe('Numeradas');
    expect(form.VARIABLES_NAMED_HELP).toContain('nombre');
    expect(form.VARIABLES_POSITIONAL_HELP).toContain('1, 2, 3');
  });
});
