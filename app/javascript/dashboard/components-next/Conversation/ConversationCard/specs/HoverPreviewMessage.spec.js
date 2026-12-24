import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import HoverPreviewMessage from '../HoverPreviewMessage.vue';
import ConversationHoverPreview from '../ConversationHoverPreview.vue';
import ConversationPreviewCard from '../ConversationPreviewCard.vue';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ({
    value: () => ({
      channel_type: 'Channel::Email',
      provider: 'google',
      name: 'Appointments',
    }),
  }),
}));

const i18n = createI18n({
  legacy: false,
  locale: 'en',
  messages: {
    en: {
      CHAT_LIST: {
        ATTACHMENTS: { file: { CONTENT: 'File Attachment' } },
        HOVER_PREVIEW: {
          CHANNEL_INBOX: '{channel} · {inbox}',
          YOU: 'You',
          PRIVATE_NOTE: 'Private note',
        },
      },
    },
  },
  missingWarn: false,
  fallbackWarn: false,
});
const message = {
  id: 1,
  message_type: 0,
  content: 'Complete message',
  created_at: 1_798_000_000,
  attachments: [],
};
const render = changes =>
  mount(HoverPreviewMessage, {
    props: { message: { ...message, ...changes } },
    global: { plugins: [i18n] },
  });

describe('hover preview messages', () => {
  it('shows long text without truncating it or inserting raw email HTML', () => {
    const content =
      '<strong>Customer request</strong><img src=x onerror="alert(1)">' +
      ' complete'.repeat(100);
    const wrapper = render({ content });
    expect(wrapper.text()).toContain('Customer request');
    expect(wrapper.text()).toContain(' complete'.repeat(100));
    expect(wrapper.find('strong').exists()).toBe(false);
    expect(wrapper.find('img').exists()).toBe(false);
  });

  it('never shows the send time of a message', () => {
    const wrapper = render({
      message_type: 1,
      attachments: [{ id: 1, file_type: 'audio', duration: 5 }],
    });
    const hour = new Intl.DateTimeFormat('en', {
      hour: '2-digit',
      minute: '2-digit',
    }).format(new Date(message.created_at * 1000));
    expect(wrapper.find('time').exists()).toBe(false);
    expect(wrapper.html()).not.toContain(hour);
    expect(wrapper.text()).toContain('You');
    expect(wrapper.text()).toContain('0:05');
    expect(wrapper.find('p').exists()).toBe(true);
    expect(wrapper.findAll('p').map(p => p.text())).not.toContain('');
  });

  it('identifies own messages and private notes without repeating the own label', () => {
    const outgoing = render({ message_type: 1 });
    expect(outgoing.text()).toContain('You');
    const note = render({ message_type: 1, private: true });
    expect(note.text()).toContain('Private note');
    expect(note.text()).not.toContain('You');
    expect(render({}).text()).not.toMatch(/You|Private note/);
  });

  it('represents an image and its caption without an interactive gallery', () => {
    const wrapper = render({
      attachments: [{ id: 1, file_type: 'image', data_url: '/order.jpg' }],
      content: 'The order',
    });
    expect(wrapper.find('img').attributes('src')).toBe('/order.jpg');
    expect(wrapper.text()).toContain('The order');
    expect(wrapper.find('button').exists()).toBe(false);
  });

  it.each(['audio', 'file', 'location'])(
    'represents a %s attachment without controls that capture the pointer',
    fileType => {
      const wrapper = render({
        attachments: [
          { id: 1, file_type: fileType, fallback_title: 'Appointment details' },
        ],
      });
      expect(wrapper.find('button').exists()).toBe(false);
      expect(wrapper.find('audio').exists()).toBe(false);
      expect(wrapper.text()).toContain(
        fileType === 'audio' ? 'audio.CONTENT' : 'Appointment details'
      );
    }
  );

  it.each(['ig_post', 'ig_story', 'share', 'story_mention'])(
    'names a %s without a label of its own instead of showing its key',
    fileType => {
      const wrapper = render({
        content: null,
        attachments: [
          {
            id: 1,
            file_type: fileType,
            data_url: 'https://www.instagram.com/p/abc/',
          },
        ],
      });
      expect(wrapper.text()).toBe('File Attachment');
    }
  );

  it('shows stored audio duration and transcription without playback controls', () => {
    const wrapper = render({
      content: '',
      attachments: [
        {
          id: 1,
          file_type: 'audio',
          duration: 78.7,
          transcribed_text: 'Can I reschedule?',
        },
      ],
    });
    expect(wrapper.text()).toContain('1:18');
    expect(wrapper.text()).toContain('Can I reschedule?');
    expect(wrapper.find('audio, button, input').exists()).toBe(false);
  });

  it.each([false, true])(
    'shows only the mobile contact line when touch is %s',
    touch => {
      const wrapper = mount(ConversationPreviewCard, {
        props: {
          touch,
          conversation: {
            id: 1,
            inbox_id: 1,
            meta: {
              sender: { name: 'Luis Mendoza' },
              assignee: { name: 'Marta' },
            },
            unread_count: 3,
          },
          messages: [
            {
              ...message,
              content_attributes: { email: { subject: 'Move appointment' } },
            },
          ],
        },
        global: { plugins: [i18n] },
      });
      expect(wrapper.find('header').exists()).toBe(touch);
      expect(wrapper.text()).toContain('Move appointment');
      expect(wrapper.text()).toContain('Complete message');
      expect(wrapper.text()).not.toMatch(/Gmail|Appointments|Marta|UNREAD/);
      expect(wrapper.find('footer, img, button, audio').exists()).toBe(false);
      if (touch) expect(wrapper.find('header').text()).toBe('Luis Mendoza');
      else expect(wrapper.text()).not.toContain('Luis Mendoza');
    }
  );

  it('mounts the existing floating component with a virtual reference beside the list', async () => {
    const anchor = document.createElement('div');
    document.body.appendChild(anchor);
    const wrapper = mount(ConversationHoverPreview, {
      attachTo: document.body,
      props: {
        conversation: {
          id: 1,
          inbox_id: 1,
          meta: { sender: { name: 'Luis Mendoza' } },
          unread_count: 1,
        },
        messages: [message],
        referenceNode: () => ({
          contextElement: anchor,
          getBoundingClientRect: () => new DOMRect(400, 200, 0, 60),
        }),
      },
      global: { plugins: [i18n] },
    });
    await new Promise(resolve => {
      setTimeout(resolve, 100);
    });
    expect(
      document.querySelectorAll('#conversation-hover-preview')
    ).toHaveLength(1);
    expect(
      document.querySelector('#conversation-hover-preview').textContent
    ).toContain('Complete message');
    expect(
      document.querySelector('#conversation-hover-preview').textContent
    ).not.toContain('Gmail');
    wrapper.unmount();
    anchor.remove();
  });
});
