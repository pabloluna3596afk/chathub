import { mount, enableAutoUnmount } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import SidebarSubGroup from '../SidebarSubGroup.vue';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { provideSidebarContext } from '../provider';

enableAutoUnmount(afterEach);

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(1),
}));

vi.mock('dashboard/composables/usePolicy', () => ({
  usePolicy: () => ({
    shouldShow: () => true,
  }),
}));

vi.mock('vue-router', () => ({
  useRouter: () => ({
    resolve: () => ({ path: '/' }),
    getRoutes: () => [],
  }),
}));

const children = [
  {
    name: 'Sales-1',
    label: 'Sales',
    to: { name: 'team_conversations' },
  },
];

const mountSubGroup = props => {
  return mount(
    {
      components: { SidebarSubGroup },
      setup() {
        provideSidebarContext({});
      },
      template: '<SidebarSubGroup v-bind="$attrs" />',
    },
    {
      attachTo: document.body,
      attrs: {
        name: 'Conversation:Teams',
        label: 'Teams',
        icon: 'i-lucide-users',
        children,
        isExpanded: true,
        collapsible: true,
        ...props,
      },
      global: {
        plugins: [
          createI18n({
            legacy: false,
            locale: 'en',
            messages: {
              en: {
                SIDEBAR_PRESENTATION: {
                  SHOW_ALL: 'Show all ({count})',
                  SHOW_LESS: 'Show less',
                },
              },
            },
          }),
        ],
        stubs: {
          SidebarGroupLeaf: {
            props: {
              label: { type: String, required: true },
              hideTreeLine: { type: Boolean, default: false },
              thinTreeLine: { type: Boolean, default: false },
            },
            template:
              '<li class="sidebar-leaf" :data-hide-tree-line="String(hideTreeLine)" :data-thin-tree-line="String(thinTreeLine)">{{ label }}</li>',
          },
        },
      },
    }
  );
};

describe('SidebarSubGroup', () => {
  let localStorageStore;

  beforeEach(() => {
    localStorageStore = {};
    Object.defineProperty(window, 'localStorage', {
      value: {
        getItem: key => localStorageStore[key] || null,
        setItem: (key, value) => {
          localStorageStore[key] = String(value);
        },
        removeItem: key => {
          delete localStorageStore[key];
        },
        clear: () => {
          localStorageStore = {};
        },
      },
      configurable: true,
    });

    window.localStorage.clear();
  });

  it('keeps sections closed until opened', async () => {
    const wrapper = mountSubGroup();
    expect(wrapper.find('button').attributes('aria-expanded')).toBe('false');
    expect(wrapper.find('.sidebar-leaf').isVisible()).toBe(false);
    await wrapper.find('button').trigger('click');
    expect(wrapper.find('.sidebar-leaf').isVisible()).toBe(true);
  });
  it('shows five candidates, expands inline and remembers the choice', async () => {
    const many = Array.from({ length: 8 }, (_, index) => ({
      ...children[0],
      name: `team-${index}`,
      label: `Team ${index}`,
    }));
    const wrapper = mountSubGroup({ children: many });
    await wrapper.find('button').trigger('click');
    expect(wrapper.findAll('.sidebar-leaf')).toHaveLength(5);
    await wrapper.findAll('button').at(-1).trigger('click');
    expect(wrapper.findAll('.sidebar-leaf')).toHaveLength(8);
    expect(
      mountSubGroup({ children: many }).findAll('.sidebar-leaf')
    ).toHaveLength(8);
  });
  it('keeps an active candidate outside the first five visible', () => {
    const many = Array.from({ length: 8 }, (_, index) => ({
      ...children[0],
      name: `team-${index}`,
      label: `Team ${index}`,
    }));
    const wrapper = mountSubGroup({ children: many, activeChild: many[7] });
    expect(wrapper.findAll('.sidebar-leaf')).toHaveLength(5);
    expect(wrapper.text()).toContain('Team 7');
    expect(wrapper.findAll('.sidebar-leaf').at(-1).isVisible()).toBe(true);
  });

  it('minimizes the section and stores it by account and section name', async () => {
    const wrapper = mountSubGroup();

    await wrapper.find('button').trigger('click');
    await wrapper.find('button').trigger('click');

    const storedSections = JSON.parse(
      window.localStorage.getItem(LOCAL_STORAGE_KEYS.SIDEBAR_MINIMIZED_SECTIONS)
    );
    expect(wrapper.find('button').attributes('aria-expanded')).toBe('false');
    expect(wrapper.find('.sidebar-leaf').isVisible()).toBe(false);
    expect(storedSections).toEqual({ '1:Conversation:Teams': true });
  });

  it('uses the stored minimized state when mounted again', () => {
    window.localStorage.setItem(
      LOCAL_STORAGE_KEYS.SIDEBAR_MINIMIZED_SECTIONS,
      JSON.stringify({ '1:Conversation:Teams': true })
    );

    const wrapper = mountSubGroup();

    expect(wrapper.find('button').attributes('aria-expanded')).toBe('false');
    expect(wrapper.find('.sidebar-leaf').isVisible()).toBe(false);
  });

  it('expands a stored minimized section when one of its children is active', () => {
    window.localStorage.setItem(
      LOCAL_STORAGE_KEYS.SIDEBAR_MINIMIZED_SECTIONS,
      JSON.stringify({ '1:Conversation:Teams': true })
    );

    const wrapper = mountSubGroup({ activeChild: children[0] });

    const storedSections = JSON.parse(
      window.localStorage.getItem(LOCAL_STORAGE_KEYS.SIDEBAR_MINIMIZED_SECTIONS)
    );
    expect(wrapper.find('button').attributes('aria-expanded')).toBe('true');
    expect(wrapper.find('.sidebar-leaf').isVisible()).toBe(true);
    expect(storedSections).toEqual({ '1:Conversation:Teams': false });
  });

  it('steps nested groups in 12px and never cuts them short', async () => {
    const many = Array.from({ length: 8 }, (_, index) => ({
      ...children[0],
      name: `item-${index}`,
      label: `Item ${index}`,
    }));
    const wrapper = mountSubGroup({ children: many, nested: true });
    await wrapper.find('button').trigger('click');
    expect(wrapper.findAll('.sidebar-leaf')).toHaveLength(8);
    expect(wrapper.findAll('button')).toHaveLength(1);
    expect(wrapper.find('ul').classes()).toContain('ltr:ps-3');
  });

  it('does not indent a group that is not nested', () => {
    expect(mountSubGroup().find('ul').classes()).not.toContain('ltr:ps-3');
  });

  it('draws a nested group as a row with icon, label and arrow that toggles', async () => {
    const wrapper = mountSubGroup({ nested: true, icon: 'i-woot-captain' });
    const row = wrapper.find('button');
    expect(row.attributes('aria-expanded')).toBe('false');
    expect(row.text()).toBe('Teams');
    expect(row.find('.i-woot-captain').exists()).toBe(true);
    expect(row.find('.i-lucide-chevron-right').exists()).toBe(true);
    await row.trigger('click');
    expect(row.attributes('aria-expanded')).toBe('true');
    expect(row.find('.i-lucide-chevron-down').exists()).toBe(true);
    expect(wrapper.find('.sidebar-leaf').isVisible()).toBe(true);
  });

  it('shows a nested group as an active parent when a child is active', () => {
    const wrapper = mountSubGroup({
      nested: true,
      icon: 'i-woot-captain',
      activeChild: children[0],
    });
    expect(wrapper.find('button').classes()).toContain('font-medium');
    expect(wrapper.find('button').attributes('aria-expanded')).toBe('true');
  });
});
