import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import { createI18n } from 'vue-i18n';
import settings from 'dashboard/i18n/locale/en/settings.json';
import conversation from 'dashboard/i18n/locale/en/conversation.json';
import MediaGrid from './MediaGrid.vue';
import MediaTile from './MediaTile.vue';

vi.mock('../provider', () => ({
  useMessageContext: () => ({
    filteredCurrentChatAttachments: ref([]),
    channelType: ref(''),
  }),
}));
const image = {
  id: 1,
  fileType: 'image',
  dataUrl: '/photo.png',
  thumbUrl: '/thumb.png',
  width: 800,
  height: 600,
};
const options = () => ({
  global: {
    plugins: [
      createI18n({
        legacy: false,
        locale: 'en',
        messages: { en: { ...settings, ...conversation } },
      }),
    ],
    stubs: { GalleryView: true },
  },
});

describe('attachment media grid', () => {
  it('keeps the reserved frame after loading an image without dimensions', async () => {
    const wrapper = mount(MediaTile, {
      ...options(),
      props: {
        attachment: { ...image, width: null, height: null },
        index: 0,
        total: 1,
      },
    });
    expect(wrapper.get('figure').classes()).toContain('aspect-[4/3]');
    await wrapper.get('img').trigger('load');
    expect(wrapper.get('figure').classes()).toContain('aspect-[4/3]');
    expect(wrapper.get('img').classes()).not.toContain('opacity-0');
  });

  it('shows duration only after native video metadata is available', async () => {
    const wrapper = mount(MediaTile, {
      ...options(),
      props: {
        attachment: {
          ...image,
          fileType: 'video',
          thumbUrl: '',
          dataUrl: '/video.mp4',
        },
        index: 0,
        total: 1,
      },
    });
    const video = wrapper.get('video');
    Object.defineProperty(video.element, 'duration', { value: 83 });
    await video.trigger('loadedmetadata');
    expect(wrapper.text()).toContain('1:23');
  });

  it('uses a video thumbnail even when it is the only tile', () => {
    const wrapper = mount(MediaTile, {
      ...options(),
      props: {
        attachment: { ...image, fileType: 'video', dataUrl: '/video.mp4' },
        index: 0,
        total: 1,
      },
    });
    expect(wrapper.get('img').attributes('src')).toBe('/thumb.png');
    expect(wrapper.find('.i-teenyicons-play-small-solid').exists()).toBe(true);
  });

  it('retries native video without loading its bytes as an image', async () => {
    const wrapper = mount(MediaTile, {
      ...options(),
      props: {
        attachment: {
          ...image,
          fileType: 'video',
          dataUrl: '/video.mp4',
          thumbUrl: '',
        },
        index: 0,
        total: 1,
      },
    });
    await wrapper.get('video').trigger('error');
    expect(wrapper.text()).toContain('Could not load');
    const retry = wrapper
      .findAll('button')
      .find(button => button.text() === 'Retry');
    await retry.trigger('click');
    expect(wrapper.find('video').exists()).toBe(true);
    await wrapper.get('video').trigger('loadeddata');
    expect(wrapper.find('[role="status"]').exists()).toBe(false);
  });

  it('reserves the single image aspect, keeps it whole and supplies accessible labels', () => {
    const wrapper = mount(MediaGrid, {
      ...options(),
      props: { items: [image], caption: 'Receipt' },
    });
    expect(wrapper.get('img').attributes('src')).toBe('/photo.png');
    expect(wrapper.get('img').classes()).toContain('object-scale-down');
    expect(wrapper.get('img').classes()).not.toContain('object-cover');
    expect(wrapper.get('img').attributes('alt')).toBe('Receipt');
    expect(wrapper.get('svg').attributes('viewBox')).toBe('0 0 800 600');
    expect(wrapper.get('button').attributes('aria-label')).toBe('Photo 1 of 1');
    expect(wrapper.html()).toContain('motion-reduce:animate-none');
  });

  it('keeps tall and tiny images whole at their natural aspect ratio', () => {
    const tall = mount(MediaGrid, {
      ...options(),
      props: { items: [{ ...image, width: 1000, height: 4000 }] },
    });
    expect(tall.get('svg').attributes('viewBox')).toBe('0 0 1000 4000');
    expect(tall.get('svg').classes()).toContain('max-h-[22rem]');
    expect(tall.get('img').classes()).toContain('object-scale-down');
    const tiny = mount(MediaGrid, {
      ...options(),
      props: { items: [{ ...image, width: 40, height: 40 }] },
    });
    expect(tiny.get('svg').attributes('width')).toBe('40');
    expect(tiny.get('svg').classes()).not.toContain('w-full');
    expect(tiny.get('figure').classes()).not.toContain('p-3');
  });

  it('has no separate expand button: the image opens on click and only download remains', async () => {
    const wrapper = mount(MediaGrid, {
      ...options(),
      props: { items: [{ ...image, id: 1 }] },
    });
    const labels = wrapper
      .findAll('button')
      .map(button => button.attributes('aria-label') || '');
    expect(labels.some(label => /expand/i.test(label))).toBe(false);
    expect(labels.filter(label => /download/i.test(label))).toHaveLength(1);
    const download = wrapper
      .findAll('button')
      .find(button => /download/i.test(button.attributes('aria-label') || ''));
    expect(download.element.parentElement.classList).toContain(
      '[@media(min-width:768px)_and_(hover:hover)_and_(pointer:fine)]:flex'
    );
    await wrapper.get('figure button').trigger('click');
    expect(
      wrapper.getComponent({ name: 'GalleryView' }).props('attachment').id
    ).toBe(1);
  });

  it('keeps a small image available to open between the touch controls', async () => {
    const wrapper = mount(MediaGrid, {
      ...options(),
      props: { items: [{ ...image, width: 40, height: 40 }] },
    });
    const frame = wrapper.get('figure');
    expect(frame.classes()).toEqual(
      expect.arrayContaining(['min-w-40', 'min-h-40'])
    );
    expect(frame.get('img').classes()).toContain('object-scale-down');
    await frame.get('button').trigger('click');
    expect(
      wrapper.getComponent({ name: 'GalleryView' }).props('attachment').id
    ).toBe(image.id);
    expect(
      wrapper.getComponent({ name: 'GalleryView' }).props('autoPlay')
    ).toBe(false);
    wrapper.unmount();
  });

  it.each(['video', 'ig_reel'])(
    'requests playback after opening a %s with one action',
    async fileType => {
      const wrapper = mount(MediaGrid, {
        ...options(),
        props: { items: [{ ...image, fileType, dataUrl: '/clip.mp4' }] },
      });
      expect(wrapper.find('.i-lucide-instagram').exists()).toBe(
        fileType === 'ig_reel'
      );
      await wrapper.get('figure button').trigger('click');
      const gallery = wrapper.getComponent({ name: 'GalleryView' });
      expect(gallery.props('autoPlay')).toBe(true);
      expect(gallery.props('attachment').file_type).toBe(fileType);
      await gallery.vm.$emit('close');
      expect(wrapper.findComponent({ name: 'GalleryView' }).exists()).toBe(
        false
      );
      wrapper.unmount();
    }
  );

  it.each([2, 3, 4, 6, 7])(
    'renders %s attachments using thumbnails and opens the selected attachment',
    async count => {
      const items = Array.from({ length: count }, (_, index) => ({
        ...image,
        id: index + 1,
      }));
      const wrapper = mount(MediaGrid, { ...options(), props: { items } });
      expect(wrapper.findAll('img')).toHaveLength(Math.min(count, 4));
      expect(wrapper.get('img').attributes('src')).toBe('/thumb.png');
      if (count === 3)
        expect(wrapper.get('figure').classes()).toContain('row-span-2');
      if (count === 7) expect(wrapper.text()).toContain('+3');
      await wrapper.findAll('figure')[1].get('button').trigger('click');
      expect(
        wrapper.getComponent({ name: 'GalleryView' }).props('attachment').id
      ).toBe(2);
    }
  );

  it('opens the fourth tile with the complete gallery, including hidden attachments', async () => {
    const items = Array.from({ length: 6 }, (_, index) => ({
      ...image,
      id: index + 1,
    }));
    const wrapper = mount(MediaGrid, { ...options(), props: { items } });
    const fourth = wrapper.findAll('figure')[3].get('button');
    expect(fourth.text()).toContain('+2');
    expect(fourth.attributes('aria-label')).toBe('Photo 4 of 6');
    await fourth.trigger('click');
    const gallery = wrapper.getComponent({ name: 'GalleryView' });
    expect(gallery.props('attachment').id).toBe(4);
    expect(gallery.props('allAttachments').map(item => item.id)).toEqual([
      1, 2, 3, 4, 5, 6,
    ]);
    await gallery.vm.$emit('close');
    expect(wrapper.findComponent({ name: 'GalleryView' }).exists()).toBe(false);
  });

  it.each([
    [800, 600],
    [600, 800],
    [1000, 4000],
    [40, 40],
    [1600, 80],
    [null, null],
  ])(
    'reserves %s × %s through load, failure and retry',
    async (width, height) => {
      const wrapper = mount(MediaTile, {
        ...options(),
        props: {
          attachment: { ...image, width, height },
          index: 0,
          total: 1,
        },
      });
      const frame = wrapper
        .get('figure')
        .classes()
        .filter(name => !name.startsWith('bg-'));
      const reservedSvg = wrapper.find('svg').exists()
        ? wrapper.get('svg').html()
        : null;
      await wrapper.get('img').trigger('load');
      await wrapper.get('img').trigger('error');
      expect(
        wrapper
          .get('figure')
          .classes()
          .filter(name => !name.startsWith('bg-'))
      ).toEqual(frame);
      if (reservedSvg) expect(wrapper.get('svg').html()).toBe(reservedSvg);
      expect(wrapper.get('[role="status"]').classes()).toContain('absolute');
      expect(wrapper.get('[role="status"]').classes()).not.toContain(
        'justify-center'
      );
      expect(wrapper.get('a').attributes('href')).toBe(image.dataUrl);
      const retry = wrapper
        .findAll('button')
        .find(button => button.text() === 'Retry');
      await retry.trigger('click');
      expect(
        wrapper
          .get('figure')
          .classes()
          .filter(name => !name.startsWith('bg-'))
      ).toEqual(frame);
      await wrapper.get('img').trigger('load');
      expect(wrapper.find('[role="status"]').exists()).toBe(false);
    }
  );

  it('shows a retry and open link on load error, then clears the error after load', async () => {
    const wrapper = mount(MediaTile, {
      ...options(),
      props: { attachment: image, index: 0, total: 1 },
    });
    await wrapper.get('img').trigger('error');
    expect(wrapper.text()).toContain('Could not load');
    expect(wrapper.text()).toContain('Retry');
    expect(wrapper.get('a').attributes('href')).toBe('/photo.png');
  });

  it('labels unavailable Instagram media without retrying', async () => {
    const wrapper = mount(MediaTile, {
      ...options(),
      props: {
        attachment: image,
        channelType: 'Channel::Instagram',
        index: 0,
        total: 1,
      },
    });
    await wrapper.get('img').trigger('error');
    expect(wrapper.text()).toContain(
      'This file is no longer available on Instagram.'
    );
    expect(wrapper.text()).not.toContain('Retry');
  });
});
