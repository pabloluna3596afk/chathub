import { ref, nextTick } from 'vue';
import { mount } from '@vue/test-utils';
import { createTooltip, destroyTooltip } from 'floating-vue';
import { vSidebarTooltip } from '../sidebarTooltip';

vi.mock('floating-vue', () => ({
  createTooltip: vi.fn((el, options) => ({
    options: ref(options),
    show: vi.fn(),
  })),
  destroyTooltip: vi.fn(),
}));

describe('sidebar tooltip overflow', () => {
  let row;
  let label;
  let width;
  beforeEach(() => {
    vi.clearAllMocks();
    row = document.createElement('a');
    row.innerHTML =
      '<span class="truncate">Patient care · https://clinic.test</span>';
    label = row.firstElementChild;
    width = 300;
    Object.defineProperties(label, {
      scrollWidth: { get: () => 250 },
      clientWidth: { get: () => width },
    });
    document.body.appendChild(row);
  });
  afterEach(() => {
    vSidebarTooltip.beforeUnmount(row);
    row.remove();
  });
  it('only shows clipped text, remeasures during resize and includes the identifier', () => {
    vSidebarTooltip.mounted(row, { value: {} });
    row.dispatchEvent(new MouseEvent('mouseenter'));
    expect(createTooltip).not.toHaveBeenCalled();
    width = 120;
    window.dispatchEvent(new Event('resize'));
    expect(createTooltip.mock.calls[0][1].content).toBe(
      'Patient care · https://clinic.test'
    );
    width = 300;
    window.dispatchEvent(new Event('resize'));
    expect(destroyTooltip).toHaveBeenLastCalledWith(row);
    expect(createTooltip).toHaveBeenCalledTimes(1);
  });
  it('always supplies the accessible name in collapsed mode', () => {
    vSidebarTooltip.mounted(row, {
      value: { content: 'Conversations', always: true },
    });
    row.dispatchEvent(new FocusEvent('focusin'));
    expect(createTooltip.mock.calls[0][1].content).toBe('Conversations');
  });
  it('uses the bottom when the measured tooltip cannot fit on the right', () => {
    width = 120;
    vSidebarTooltip.mounted(row, { value: {} });
    row.dispatchEvent(new MouseEvent('mouseenter'));
    const popper = document.createElement('div');
    popper.id = 'sidebar-tooltip-test';
    popper.getBoundingClientRect = () => ({ width: window.innerWidth });
    document.body.appendChild(popper);
    row.setAttribute('aria-describedby', popper.id);
    const tooltip = createTooltip.mock.results[0].value;
    tooltip.options.value.onApplyShow();
    expect(tooltip.options.value.placement).toBe('bottom');
    popper.remove();
  });
});

describe('sidebar tooltip disposal', () => {
  it('removes an open row when a component and its caller share the directive', async () => {
    const shown = ref(true);
    const Row = {
      setup: () => ({ rowLabel: 'Long row' }),
      directives: { sidebarTooltip: vSidebarTooltip },
      template: `<button v-sidebar-tooltip="{content: 'Inside', always: true}">{{ rowLabel }}</button>`,
    };
    const wrapper = mount(
      {
        components: { Row },
        directives: { sidebarTooltip: vSidebarTooltip },
        setup: () => ({ shown }),
        template: `<Row v-if="shown" v-sidebar-tooltip="{content: 'Outside', always: true}" />`,
      },
      { attachTo: document.body }
    );
    let completed = false;
    try {
      await wrapper.get('button').trigger('mouseenter');
      shown.value = false;
      await nextTick();
      expect(wrapper.find('button').exists()).toBe(false);
      expect(destroyTooltip).toHaveBeenCalled();
      completed = true;
    } finally {
      if (completed) wrapper.unmount();
      else wrapper.element.remove();
    }
  });
});
