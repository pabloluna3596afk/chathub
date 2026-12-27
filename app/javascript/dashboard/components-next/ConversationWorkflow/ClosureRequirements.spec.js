import { mount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import API from 'dashboard/api/conversations';
import { useAlert } from 'dashboard/composables';
import Panel from './ClosureRequirements.vue';
import spanishMessages from 'dashboard/i18n/locale/es/businessRules.json';
import englishMessages from 'dashboard/i18n/locale/en/businessRules.json';

vi.mock('dashboard/composables/store');
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params = {}) => `${key} ${params.label || ''}`.trim(),
  }),
}));
vi.mock('dashboard/api/conversations', () => ({
  default: { getClosureRequirements: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: ref({ settings: {} }) }),
}));

const missing = {
  code: 'required_on_resolve',
  attribute_model: 'conversation',
  attribute_key: 'total',
};
const definition = {
  attribute_key: 'total',
  attribute_model: 'conversation_attribute',
  attribute_display_name: 'Total',
  attribute_display_type: 'currency',
};

describe.each([
  [
    'es',
    spanishMessages,
    'Falta 1 dato para resolver',
    'Faltan 2 datos para resolver',
  ],
  [
    'en',
    englishMessages,
    'Missing 1 item to resolve',
    'Missing 2 items to resolve',
  ],
])('resolution wording in %s', (locale, messages, singular, plural) => {
  it('uses the correct singular and plural with the actual i18n formatter', async () => {
    const { createI18n } = await vi.importActual('vue-i18n');
    const { t } = createI18n({
      legacy: false,
      locale,
      messages: { [locale]: messages },
    }).global;

    expect(t('BUSINESS_RULES.CLOSURE.TITLE', { count: 1 }, 1)).toBe(singular);
    expect(t('BUSINESS_RULES.CLOSURE.TITLE', { count: 2 }, 2)).toBe(plural);
  });
});

describe('closing requirements panel', () => {
  let dispatch;

  beforeEach(() => {
    dispatch = vi.fn().mockResolvedValue(undefined);
    useStore.mockReturnValue({ dispatch });
    const contact = { custom_attributes: { existing: 'kept' } };
    useMapGetter.mockImplementation(key =>
      ref(key === 'attributes/getAttributes' ? [definition] : () => contact)
    );
    API.getClosureRequirements.mockResolvedValue({
      data: { errors: [missing] },
    });
  });

  it('shows only missing fields and deduplicates requirements from several rules', async () => {
    API.getClosureRequirements.mockResolvedValue({
      data: { errors: [missing, { ...missing, reason: 'Second rule' }] },
    });
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open' } },
    });
    await flushPromises();
    expect(wrapper.text()).toContain('Total');
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(wrapper.text()).not.toContain('existing');
    wrapper.unmount();
  });

  it('saves a single field in its existing store action and disappears when complete', async () => {
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open' } },
      global: {
        stubs: {
          CustomAttribute: {
            props: ['attributeKey'],
            emits: ['update'],
            methods: { onEdit() {} },
            template:
              '<button @click="$emit(\'update\', attributeKey, 25)">Save field</button>',
          },
        },
      },
    });
    await flushPromises();
    await wrapper.get('button').trigger('click');
    await flushPromises();
    API.getClosureRequirements.mockResolvedValue({ data: { errors: [] } });
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('updateCustomAttributes', {
      conversationId: 8,
      customAttributes: { total: 25 },
    });
    expect(wrapper.find('section').exists()).toBe(false);
    wrapper.unmount();
  });

  it('keeps the field visible after a failed write', async () => {
    dispatch.mockRejectedValue(new Error('422'));
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open' } },
      global: {
        stubs: {
          CustomAttribute: {
            emits: ['update'],
            methods: { onEdit() {} },
            template:
              "<button @click=\"$emit('update', 'total', 25)\">Save field</button>",
          },
        },
      },
    });
    await flushPromises();
    await wrapper.get('button').trigger('click');
    await flushPromises();
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(wrapper.find('section').exists()).toBe(true);
    expect(useAlert).toHaveBeenCalled();
    wrapper.unmount();
  });

  it('offers retry when requirements cannot be loaded', async () => {
    API.getClosureRequirements.mockRejectedValue(new Error('offline'));
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open' } },
    });
    await flushPromises();
    expect(wrapper.find('button').exists()).toBe(true);
    wrapper.unmount();
  });

  it('does not recheck closing requirements when an ordinary message arrives', async () => {
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open', messages: [] } },
    });
    await flushPromises();
    await wrapper.setProps({
      conversation: {
        id: 8,
        status: 'open',
        messages: [{ id: 9, private: false }],
      },
    });
    await flushPromises();
    expect(API.getClosureRequirements).toHaveBeenCalledTimes(1);
    wrapper.unmount();
  });

  it('rechecks the server after a required value changes outside the panel', async () => {
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open', custom_attributes: {} } },
    });
    await flushPromises();
    API.getClosureRequirements.mockResolvedValue({ data: { errors: [] } });
    await wrapper.setProps({
      conversation: { id: 8, status: 'open', custom_attributes: { total: 25 } },
    });
    await flushPromises();
    expect(API.getClosureRequirements).toHaveBeenCalledTimes(2);
    expect(wrapper.find('section').exists()).toBe(false);
    wrapper.unmount();
  });

  it('shows each blocking label without presenting them as missing fields', async () => {
    API.getClosureRequirements.mockResolvedValue({
      data: {
        errors: [
          { code: 'forbid_status_if', label: 'hold' },
          { code: 'forbid_status_if', label: 'urgent' },
        ],
      },
    });
    const wrapper = mount(Panel, {
      props: { conversation: { id: 8, status: 'open' } },
    });
    await flushPromises();
    expect(wrapper.text()).toContain('hold');
    expect(wrapper.text()).toContain('urgent');
    expect(wrapper.get('h3').text()).toBe(
      'BUSINESS_RULES.CLOSURE.BLOCKED_TITLE'
    );
    expect(wrapper.findAll('button')).toHaveLength(0);
    wrapper.unmount();
  });
});
