import { createTooltip } from 'floating-vue';
import { mount } from '@vue/test-utils';
import { withFullI18n } from 'test-i18n';
import tooltip from 'dashboard/helper/conversationTooltip';
import { installNativeTitleTooltip } from 'dashboard/helper/nativeTitleTooltip';
import SettingsFilterDropdown from '../SettingsFilterDropdown.vue';

withFullI18n('es');

vi.mock('floating-vue', async importOriginal => ({
  ...(await importOriginal()),
  createTooltip: vi.fn(() => ({ show: vi.fn(), options: { value: {} } })),
  destroyTooltip: vi.fn(),
}));

const options = ['Atención', 'Citas', 'Información'].map(value => ({
  value,
  label: value,
}));

describe('SettingsFilterDropdown tooltip', () => {
  let dispose;
  beforeEach(() => {
    vi.useFakeTimers();
    dispose = installNativeTitleTooltip(document, null);
  });
  afterEach(() => {
    dispose();
    vi.useRealTimers();
    document.body.replaceChildren();
  });

  const hover = value => {
    const wrapper = mount(SettingsFilterDropdown, {
      props: { label: 'Categoría', options, multiple: true, modelValue: value },
      global: { directives: { tooltip } },
      attachTo: document.body,
    });
    const event = new MouseEvent('pointerover', { bubbles: true });
    Object.defineProperty(event, 'pointerType', { value: 'mouse' });
    wrapper
      .find('[data-testid="filter-action"], button')
      .element.dispatchEvent(event);
    vi.advanceTimersByTime(200);
    return wrapper;
  };

  it('lists every value of a multiple filter on hover, even when none is cut', () => {
    createTooltip.mockClear();
    hover(['Citas', 'Atención']);
    expect(createTooltip).toHaveBeenCalledTimes(1);
    expect(createTooltip.mock.calls[0][1].content).toBe('Citas, Atención');
  });

  it('adds no tooltip for a single visible value', () => {
    createTooltip.mockClear();
    hover(['Citas']);
    expect(createTooltip).not.toHaveBeenCalled();
  });
});
