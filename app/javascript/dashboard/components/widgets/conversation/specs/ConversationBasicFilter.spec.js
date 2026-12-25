import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import en from 'dashboard/i18n/locale/en/chatlist.json';
import es from 'dashboard/i18n/locale/es/chatlist.json';
import wootConstants from 'dashboard/constants/globals';
import ConversationBasicFilter from '../ConversationBasicFilter.vue';
import SelectMenu from 'dashboard/components-next/selectmenu/SelectMenu.vue';

const { dispatch, updateUISettings, language, account } = vi.hoisted(() => ({
  dispatch: vi.fn(),
  updateUISettings: vi.fn(),
  language: { value: 'en' },
  account: { last_message_sort_ready: true },
}));
vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({ currentAccount: ref(account) }),
}));
vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: key => ({
    value: {
      getConversationSortOptions: Object.values(wootConstants.SORT_BY_TYPE),
      getChatStatusFilter: 'open',
      getChatSortFilter: 'last_activity_at_desc',
      'attributes/getAttributesByModel': () => [
        {
          attribute_key: 'amount',
          attribute_display_name: 'Amount',
          attribute_display_type: 'number',
        },
      ],
    }[key],
  }),
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ updateUISettings }),
}));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params = {}) => {
      const messages = language.value === 'es' ? es : en;
      const text =
        key.split('.').reduce((value, part) => value?.[part], messages) || key;
      return text.replace(/\{(\w+)\}/g, (_, name) => params[name]);
    },
  }),
}));

describe('ConversationBasicFilter', () => {
  let wrapper;
  beforeEach(() => {
    account.last_message_sort_ready = true;
    language.value = 'en';
  });
  afterEach(() => wrapper?.unmount());

  it('keeps status, sender and custom orders alongside the upstream sections', async () => {
    wrapper = mount(ConversationBasicFilter, {
      global: {
        stubs: { DropdownFloating: { template: '<div><slot /></div>' } },
      },
    });
    await wrapper.get('button').trigger('click');
    const statusMenu = wrapper.findComponent(SelectMenu);
    expect(statusMenu.props('options').map(option => option.value)).toEqual([
      'open',
      'resolved',
      'pending',
      'snoozed',
      'all',
    ]);
    expect(wrapper.text()).toContain('Last sender');
    expect(wrapper.text()).toContain('Amount');
    const sortButtons = wrapper.findAll('button[aria-pressed]');
    expect(sortButtons.length).toBe(
      Object.values(wootConstants.SORT_BY_TYPE).length + 2
    );
    await sortButtons
      .find(button => button.attributes('aria-label').includes('Last message'))
      .trigger('click');
    expect(dispatch).toHaveBeenCalledWith(
      'setChatSortFilter',
      'last_message_at_desc'
    );
    expect(updateUISettings).toHaveBeenCalledWith({
      conversations_filter_by: {
        status: 'open',
        order_by: 'last_message_at_desc',
      },
    });
  });

  it('leaves the saved status alone when the view has its own', async () => {
    dispatch.mockClear();
    updateUISettings.mockClear();
    wrapper = mount(ConversationBasicFilter, {
      props: { viewStatus: 'all' },
      global: {
        stubs: { DropdownFloating: { template: '<div><slot /></div>' } },
      },
    });
    await wrapper.get('button').trigger('click');
    const statusMenu = wrapper.findComponent(SelectMenu);
    expect(statusMenu.props('modelValue')).toBe('all');

    statusMenu.vm.$emit('update:modelValue', 'resolved');
    expect(wrapper.emitted('changeFilter')).toEqual([['resolved', 'status']]);
    expect(dispatch).not.toHaveBeenCalled();
    expect(updateUISettings).not.toHaveBeenCalled();
  });

  it('does not offer public-message sorting until the historical fill completes', async () => {
    account.last_message_sort_ready = false;
    wrapper = mount(ConversationBasicFilter, {
      global: {
        stubs: { DropdownFloating: { template: '<div><slot /></div>' } },
      },
    });
    await wrapper.get('button').trigger('click');
    expect(
      wrapper
        .findAll('button[aria-pressed]')
        .some(button =>
          button
            .attributes('aria-label')
            .startsWith(en.CHAT_LIST.SORT_MENU.GROUPS.LAST_MESSAGE)
        )
    ).toBe(false);
    expect(wrapper.text()).toContain('Last sender');
  });

  it.each(['en', 'es'])(
    'renders the grouped menu without untranslated keys in %s',
    async locale => {
      language.value = locale;
      wrapper = mount(ConversationBasicFilter, {
        global: {
          stubs: { DropdownFloating: { template: '<div><slot /></div>' } },
        },
      });
      await wrapper.get('button').trigger('click');
      expect(wrapper.text()).not.toContain('CHAT_LIST.');
      expect(wrapper.text()).toContain(
        locale === 'es' ? 'Último mensaje público' : 'Last message'
      );
    }
  );
});
