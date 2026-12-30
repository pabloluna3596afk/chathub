import { ref } from 'vue';
import { mount } from '@vue/test-utils';
import Base from '../bubbles/Base.vue';
import { MESSAGE_VARIANTS } from '../constants';

const context = {};
vi.mock('../provider.js', () => ({ useMessageContext: () => context }));

const render = (props = {}) =>
  mount(Base, {
    props,
    global: {
      stubs: {
        MessageMeta: {
          name: 'MessageMeta',
          props: ['showTimestamp', 'onMedia'],
          template:
            '<div data-meta :data-time="showTimestamp"><slot name="captain" /></div>',
        },
        CaptainGenerationDetails: {
          template: '<div data-captain><slot name="meta" /></div>',
        },
        ReplyPreview: true,
      },
    },
  });

describe('bubble metadata composition', () => {
  beforeEach(() =>
    Object.assign(context, {
      id: ref(9),
      captainDecisionAvailable: ref(false),
      content: ref('Message'),
      attachments: ref([]),
      messageActions: undefined,
      variant: ref('agent'),
      orientation: ref('right'),
      inReplyTo: ref(null),
      shouldGroupWithNext: ref(false),
      contentAttributes: ref({}),
      contentType: ref('text'),
      sender: ref({ type: 'User' }),
    })
  );

  it('hides repeated time for ordinary intermediate messages', () => {
    context.shouldGroupWithNext.value = true;
    expect(render().find('[data-meta]').exists()).toBe(false);
  });

  it('preserves interactive metadata and status colors over uncaptioned media', () => {
    context.content.value = '';
    context.attachments.value = [{ fileType: 'image' }];
    const wrapper = render({ media: true });
    const meta = wrapper.getComponent({ name: 'MessageMeta' });
    expect(meta.props('onMedia')).toBe(true);
    expect(meta.classes()).toEqual(
      expect.arrayContaining([
        '[&_time]:pointer-events-auto',
        '[&_button]:pointer-events-auto',
        '[&_[role=img]]:pointer-events-auto',
      ])
    );
    expect(meta.classes()).not.toContain('[&_[role=img]]:!text-white');
    expect(meta.classes()).toContain('bg-n-black/70');
    expect(wrapper.findAll('[data-meta]')).toHaveLength(1);
    wrapper.unmount();
  });

  it.each(['agent', 'user', 'private', 'template'])(
    'preserves bottom padding when the %s text has no metadata',
    variant => {
      context.variant.value = variant;
      context.shouldGroupWithNext.value = true;
      const wrapper = render({ contentClass: 'px-3 pt-2' });
      expect(wrapper.find('[data-meta]').exists()).toBe(false);
      expect(wrapper.get('[data-bubble-content]').classes()).toContain('pb-2');
    }
  );

  it('does not add padding to full-bleed media or explicitly hidden metadata', () => {
    context.shouldGroupWithNext.value = true;
    expect(render().get('[data-bubble-content]').classes()).not.toContain(
      'pb-2'
    );
    expect(
      render({ hideMeta: true, contentClass: 'p-2' })
        .get('[data-bubble-content]')
        .classes()
    ).not.toContain('pb-2');
  });

  it.each(['macro', 'automation', 'flow'])(
    'preserves %s on grouped messages',
    type => {
      context.shouldGroupWithNext.value = true;
      context.contentAttributes.value = { messageSource: { type, id: 2 } };
      const wrapper = render();
      expect(wrapper.get('[data-meta]').attributes('data-time')).toBe('false');
    }
  );

  it('mounts the existing Captain component with metadata on grouped replies', () => {
    context.shouldGroupWithNext.value = true;
    context.sender.value = { type: 'captain_assistant' };
    context.captainDecisionAvailable.value = true;
    const wrapper = render();
    expect(wrapper.find('[data-captain] [data-meta]').exists()).toBe(true);
    expect(wrapper.get('[data-meta]').attributes('data-time')).toBe('false');
  });

  it('updates the explanation control when server availability arrives', async () => {
    const wrapper = render();
    expect(wrapper.find('[data-captain]').exists()).toBe(false);
    context.captainDecisionAvailable.value = true;
    await wrapper.vm.$nextTick();
    expect(wrapper.get('[data-captain]').attributes('message-id')).toBe('9');
    context.captainDecisionAvailable.value = false;
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-captain]').exists()).toBe(false);
  });

  it('preserves the private handoff note and its details', () => {
    context.variant.value = 'private';
    context.contentAttributes.value = { captainHandoff: {} };
    context.captainDecisionAvailable.value = true;
    const wrapper = render();
    expect(wrapper.classes()).toContain('bg-n-solid-amber');
    expect(wrapper.find('[data-captain]').exists()).toBe(true);
  });

  it('uses the shared metadata spacing for every message variant', () => {
    context.variant.value = 'email';
    const wrapper = render();
    const meta = wrapper.get('[data-meta]');
    expect(meta.classes()).toEqual(
      expect.arrayContaining([
        'mt-1',
        'px-2.5',
        'pb-1.5',
        'justify-end',
        'text-n-slate-11',
      ])
    );
    expect(meta.classes()).not.toContain('absolute');
  });

  it.each(Object.values(MESSAGE_VARIANTS))(
    'provides an explicit background for the %s variant',
    variant => {
      context.variant.value = variant;
      const classes = render().classes();
      expect(classes.some(className => className.startsWith('bg-'))).toBe(true);
    }
  );

  it('keeps the sticker variant transparent by design', () => {
    context.contentType.value = 'sticker';
    const wrapper = render();
    expect(wrapper.classes()).toContain('bg-transparent');
    expect(wrapper.classes()).toContain('shadow-none');
    expect(wrapper.get('[data-meta]').classes()).toContain('text-n-slate-1');
    expect(wrapper.get('[data-meta]').classes()).toContain(
      'dark:text-n-slate-12'
    );
  });

  it.each([
    ['left', 'rounded-es-none'],
    ['right', 'rounded-ee-none'],
  ])('keeps the %s tail on its logical side in RTL', (orientation, corner) => {
    context.orientation.value = orientation;
    expect(render().classes()).toContain(corner);
  });

  it('does not create a meta row for activities or an explicit hideMeta', async () => {
    const wrapper = render({ hideMeta: true });
    expect(wrapper.find('[data-meta]').exists()).toBe(false);
    context.variant.value = 'activity';
    await wrapper.setProps({ hideMeta: false });
    expect(wrapper.find('[data-meta]').exists()).toBe(false);
  });
  it.each([false, true])(
    'opens the shared menu and reflects its state with media %s',
    async media => {
      if (media) context.attachments.value = [{ fileType: 'image' }];
      const open = vi.fn();
      const setTrigger = vi.fn();
      context.messageActions = {
        visible: ref(true),
        expanded: ref(false),
        open,
        setTrigger,
      };
      const wrapper = render({ media });
      const button = wrapper.get('button[aria-haspopup="menu"]');
      if (media) expect(button.classes()).toContain('!size-6');
      expect(
        wrapper.get('[data-message-actions-overlay]').element.parentElement
      ).toBe(wrapper.element);
      expect(setTrigger).toHaveBeenCalled();
      await button.trigger('click');
      expect(open).toHaveBeenCalledOnce();
      context.messageActions.expanded.value = true;
      await wrapper.vm.$nextTick();
      expect(button.attributes('aria-expanded')).toBe('true');
      expect(button.attributes('aria-controls')).toBe('message-actions-9');
      context.messageActions.visible.value = false;
      await wrapper.vm.$nextTick();
      expect(wrapper.find('[data-message-actions-overlay]').exists()).toBe(
        media
      );
      expect(wrapper.find('button[aria-haspopup="menu"]').exists()).toBe(false);
      wrapper.unmount();
    }
  );

  it('keeps the player clear when its action overlay is hidden', () => {
    context.messageActions = {
      visible: ref(true),
      expanded: ref(false),
      open: vi.fn(),
      setTrigger: vi.fn(),
    };

    const wrapper = render({ hideActionsOverlay: true });

    expect(wrapper.find('[data-message-actions-overlay]').exists()).toBe(false);
  });

  it.each([
    ['user', 'from-white'],
    ['agent', 'from-[#dcf8c6]'],
    ['private', 'from-n-solid-amber'],
  ])(
    'matches the %s bubble background behind its menu',
    (variant, gradient) => {
      context.variant.value = variant;
      context.messageActions = {
        visible: ref(true),
        expanded: ref(false),
        open: vi.fn(),
        setTrigger: vi.fn(),
      };
      const wrapper = render();
      expect(wrapper.get('[data-message-actions-fade]').classes()).toContain(
        gradient
      );
      wrapper.unmount();
    }
  );

  it('keeps the message menu free of a gradient over media bubbles', () => {
    context.content.value = '';
    context.attachments.value = [{ fileType: 'image' }];
    context.messageActions = {
      visible: ref(true),
      expanded: ref(false),
      open: vi.fn(),
      setTrigger: vi.fn(),
    };
    const wrapper = render({ media: true });
    expect(wrapper.find('[data-message-actions-overlay]').exists()).toBe(true);
    expect(wrapper.find('[data-message-actions-fade]').exists()).toBe(false);
    wrapper.unmount();
  });

  it('keeps private media metadata in the ordinary develop row', () => {
    context.variant.value = 'private';
    context.content.value = '';
    context.attachments.value = [{ fileType: 'image' }];
    const wrapper = render({ media: true });
    expect(wrapper.classes()).not.toContain('p-[0.1875rem]');
    const meta = wrapper.getComponent({ name: 'MessageMeta' });
    expect(meta.props('onMedia')).toBe(false);
    expect(meta.classes()).toEqual(
      expect.arrayContaining(['mt-1', 'px-2.5', 'pb-1.5'])
    );
    expect(meta.classes()).not.toContain('absolute');
  });

  it('uses identical controls together for media download and actions', () => {
    context.attachments.value = [{ fileType: 'image', dataUrl: '/photo.jpg' }];
    context.messageActions = {
      visible: ref(true),
      expanded: ref(false),
      open: vi.fn(),
      setTrigger: vi.fn(),
    };
    const wrapper = render({ media: true });
    const buttons = wrapper.findAll('button');
    expect(buttons).toHaveLength(2);
    expect(buttons[0].element.parentElement).toBe(
      buttons[1].element.parentElement
    );
    const withoutTooltip = button =>
      button.classes().filter(name => name !== 'v-popper--has-tooltip');
    expect(withoutTooltip(buttons[0])).toEqual(withoutTooltip(buttons[1]));
    expect(buttons[0].element.parentElement.classList.contains('gap-0.5')).toBe(
      true
    );
  });
});
