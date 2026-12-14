import { shallowMount } from '@vue/test-utils';
import { ref } from 'vue';
import Video from '../Video.vue';

vi.mock('../../provider.js', () => ({
  useMessageContext: () => ({
    attachments: ref([{ fileType: 'video', dataUrl: '/vertical.mp4' }]),
    filteredCurrentChatAttachments: ref([]),
  }),
}));

describe('video bubble', () => {
  it('uses the shared media tile and gallery for video playback', () => {
    const wrapper = shallowMount(Video, {
      global: { stubs: { BaseBubble: { template: '<div><slot /></div>' } } },
    });
    const media = wrapper.getComponent({ name: 'MediaGrid' });
    expect(media.props('items')).toEqual([
      { fileType: 'video', dataUrl: '/vertical.mp4' },
    ]);
    expect(wrapper.find('video').exists()).toBe(false);
  });
});
