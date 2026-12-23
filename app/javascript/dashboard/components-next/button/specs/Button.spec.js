import { mount } from '@vue/test-utils';
import Button from '../Button.vue';

const intentStyles = {
  primary: { color: 'blue', variant: 'solid' },
  secondary: { color: 'slate', variant: 'solid' },
  tertiary: { color: 'slate', variant: 'ghost' },
  link: { color: 'blue', variant: 'link' },
  destructive: { color: 'ruby', variant: 'solid' },
};

describe('Button intent', () => {
  it.each(Object.entries(intentStyles))(
    'maps %s to its color and variant defaults',
    (intent, style) => {
      const withIntent = mount(Button, {
        props: { label: 'Action', intent },
      });
      const explicitStyle = mount(Button, {
        props: { label: 'Action', ...style },
      });

      expect(withIntent.classes()).toEqual(explicitStyle.classes());
    }
  );

  it.each([
    ['primary', { color: 'ruby' }, {}],
    ['secondary', { variant: 'outline' }, {}],
    ['tertiary', {}, { ghost: '' }],
    ['destructive', {}, { blue: '', outline: '' }],
    ['link', { color: 'teal', variant: 'faded' }, {}],
  ])('preserves existing overrides for %s', (intent, overrides, attrs) => {
    const withIntent = mount(Button, {
      props: { label: 'Action', intent, ...overrides },
      attrs,
    });
    const withoutIntent = mount(Button, {
      props: { label: 'Action', ...overrides },
      attrs,
    });

    expect(withIntent.classes()).toEqual(withoutIntent.classes());
  });

  it('ignores an invalid intent', () => {
    const invalid = mount(Button, {
      props: { label: 'Action', intent: 'danger' },
    });
    const defaultButton = mount(Button, { props: { label: 'Action' } });

    expect(invalid.classes()).toEqual(defaultButton.classes());
  });
});

describe('Button alignment', () => {
  it('supports spreading selector labels and keeps action buttons centered by default', () => {
    const selector = mount(Button, {
      props: { label: 'All states', justify: 'between' },
    });
    const action = mount(Button, { props: { label: 'Update contact' } });

    expect(selector.classes()).toContain('justify-between');
    expect(action.classes()).toContain('justify-center');
  });
});

describe('Button control scale', () => {
  it.each([
    ['xs', 'h-ctl-xs', 'text-xs'],
    ['sm', 'h-ctl', 'text-ctl'],
    ['md', 'h-ctl', 'text-ctl'],
    ['lg', 'h-ctl-lg', 'text-sm'],
  ])('sizes %s with the shared control tokens', (size, height, font) => {
    const wrapper = mount(Button, { props: { label: 'Action', size } });
    expect(wrapper.classes()).toEqual(
      expect.arrayContaining([height, font, 'rounded-ctl'])
    );
  });

  it('uses the same height for icon-only buttons and defaults to md', () => {
    const iconOnly = mount(Button, { props: { icon: 'i-lucide-plus' } });
    expect(iconOnly.classes()).toEqual(
      expect.arrayContaining(['h-ctl', 'w-ctl'])
    );
  });

  it('weighs primary actions at 500 and secondary ones at 400', () => {
    const primary = mount(Button, {
      props: { label: 'Save', intent: 'primary' },
    });
    const secondary = mount(Button, {
      props: { label: 'Cancel', intent: 'secondary' },
    });
    expect(primary.classes()).toContain('font-medium');
    expect(primary.classes()).toContain('shadow-ctl-primary');
    expect(secondary.classes()).toContain('font-normal');
  });

  it('paints slate solid and outline as the raised surface, faded and ghost flat', () => {
    const classesOf = variant =>
      mount(Button, {
        props: { label: 'A', color: 'slate', variant },
      }).classes();
    ['solid', 'outline'].forEach(variant => {
      expect(classesOf(variant)).toEqual(
        expect.arrayContaining(['bg-ctl-raised', 'shadow-ctl-raised'])
      );
    });
    ['faded', 'ghost'].forEach(variant => {
      expect(classesOf(variant)).not.toContain('shadow-ctl-raised');
    });
  });

  it('marks the loading state', () => {
    const wrapper = mount(Button, {
      props: { label: 'Save', isLoading: true },
    });
    expect(wrapper.classes()).toContain('cursor-progress');
  });
});

describe('Button height ladder and touch targets', () => {
  it('measures the same in sm and md so rows never mix heights', () => {
    const heightOf = size =>
      mount(Button, { props: { label: 'A', size } })
        .classes()
        .filter(name => /^h-ctl/.test(name));
    expect(heightOf('sm')).toEqual(['h-ctl']);
    expect(heightOf('md')).toEqual(['h-ctl']);
  });

  it('uses 44 px on touch screens without any provider, except xs', () => {
    ['sm', 'md', 'lg'].forEach(size => {
      const wrapper = mount(Button, { props: { label: 'A', size } });
      expect(wrapper.classes()).toContain('[@media(hover:none)]:h-ctl-touch');
    });
    const xs = mount(Button, { props: { icon: 'i-lucide-x', size: 'xs' } });
    expect(xs.classes()).toContain('h-ctl-xs');
    expect(xs.classes()).not.toContain('[@media(hover:none)]:h-ctl-touch');
  });

  it('widens only the tap area when the consumer or xs fixes the size', () => {
    [
      { size: 'xs', icon: 'i-lucide-x' },
      { size: 'sm', label: 'A' },
      { size: 'md', label: 'A' },
    ].forEach(props => {
      const wrapper = mount(Button, {
        props,
        attrs: { class: '!size-6' },
      });
      expect(wrapper.classes()).toContain('!size-6');
      expect(wrapper.classes()).toEqual(
        expect.arrayContaining([
          "[@media(hover:none)]:before:content-['']",
          '[@media(hover:none)]:before:[width:max(100%,2.75rem)]',
          '[@media(hover:none)]:before:[height:max(100%,2.75rem)]',
        ])
      );
    });
  });
});

it('keeps links free of the enlarged tap area so they do not cover nearby text', () => {
  const area = '[@media(hover:none)]:before:[height:max(100%,2.75rem)]';
  const link = mount(Button, { props: { label: 'More', variant: 'link' } });
  const solid = mount(Button, { props: { label: 'More' } });
  expect(link.classes()).not.toContain(area);
  expect(solid.classes()).toContain(area);
});
