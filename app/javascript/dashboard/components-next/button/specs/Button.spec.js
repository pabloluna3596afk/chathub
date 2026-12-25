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
  it.each(['blue', 'ruby', 'amber', 'slate', 'teal'])(
    'keeps %s links free of underlines with a keyboard focus ring',
    color => {
      const wrapper = mount(Button, {
        props: { label: 'More', variant: 'link', color },
      });
      expect(wrapper.classes()).toEqual(
        expect.arrayContaining([
          'no-underline',
          'font-medium',
          'focus-visible:ring-2',
          'focus-visible:ring-n-blue-11',
        ])
      );
      expect(
        wrapper.classes().some(name => /(?:^|:)underline/.test(name))
      ).toBe(false);
    }
  );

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

  it('paints slate solid, faded and outline as the raised surface and ghost flat', () => {
    const classesOf = variant =>
      mount(Button, {
        props: { label: 'A', color: 'slate', variant },
      }).classes();
    ['solid', 'faded', 'outline'].forEach(variant => {
      expect(classesOf(variant)).toEqual(
        expect.arrayContaining(['bg-ctl-raised', 'shadow-ctl-raised'])
      );
    });
    ['ghost'].forEach(variant => {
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

  it('keeps the compact drawn size on touch screens', () => {
    ['xs', 'sm', 'md', 'lg'].forEach(size => {
      [{ label: 'A' }, { icon: 'i-lucide-x' }].forEach(content => {
        const drawn = mount(Button, { props: { ...content, size } })
          .classes()
          .filter(name => /hover:none\)\]:(min-)?[hw]-/.test(name));
        expect(drawn).toEqual([]);
      });
    });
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
          // Neighbouring xs buttons sit 4 px apart, so theirs grows in height.
          props.size === 'xs'
            ? '[@media(hover:none)]:before:[width:max(100%,1.75rem)]'
            : '[@media(hover:none)]:before:[width:max(100%,2.5rem)]',
          '[@media(hover:none)]:before:[height:max(100%,2.5rem)]',
        ])
      );
    });
  });
});

it('keeps links free of the enlarged tap area so they do not cover nearby text', () => {
  const area = '[@media(hover:none)]:before:[height:max(100%,2.5rem)]';
  const link = mount(Button, { props: { label: 'More', variant: 'link' } });
  const solid = mount(Button, { props: { label: 'More' } });
  expect(link.classes()).not.toContain(area);
  expect(solid.classes()).toContain(area);
});

describe('Button states', () => {
  it.each(['aria-pressed', 'aria-checked', 'aria-expanded'])(
    'marks a raised grey button as selected through %s',
    name => {
      const build = value =>
        mount(Button, {
          props: { icon: 'i-lucide-x', color: 'slate', variant: 'faded' },
          attrs: { [name]: value },
        }).classes();

      expect(build(true)).toContain('!bg-n-hover-strong');
      expect(build(false)).not.toContain('!bg-n-hover-strong');
    }
  );

  it('turns an icon-only delete button red on hover only', () => {
    const wrapper = mount(Button, {
      props: { icon: 'i-lucide-trash', color: 'slate', variant: 'ghost' },
    });

    expect(wrapper.classes()).toContain('hover:enabled:!text-n-ruby-11');
    expect(wrapper.classes()).not.toContain('text-n-ruby-11');
  });
});
