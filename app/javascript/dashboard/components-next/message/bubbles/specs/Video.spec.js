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
  it('preserves the native video controls and develop metadata layout', () => {
    const wrapper = shallowMount(Video, {
      global: { stubs: { BaseBubble: { template: '<div><slot /></div>' } } },
    });
    const video = wrapper.get('video');
    expect(video.attributes('controls')).toBeDefined();
    expect(video.attributes('src')).toBe('/vertical.mp4');
    expect(
      wrapper.get('[data-bubble-name="video"]').attributes('content-class')
    ).toBe('p-1');
    expect(wrapper.findComponent({ name: 'MediaGrid' }).exists()).toBe(false);
  });
});
