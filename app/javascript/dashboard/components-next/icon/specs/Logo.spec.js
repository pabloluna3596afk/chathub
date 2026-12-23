import { mount } from '@vue/test-utils';
import { ref, nextTick } from 'vue';
import Logo from '../Logo.vue';
const config = ref({});
vi.mock('dashboard/composables/store', () => ({ useMapGetter: () => config }));
describe('brand thumbnails', () => {
  beforeEach(() => {
    config.value = {};
  });
  it('uses the official light and dark marks when no custom thumbnail is configured', () => {
    const wrapper = mount(Logo, { attrs: { class: 'size-5' } });
    const images = wrapper.findAll('img');
    expect(images[0].attributes('src')).toBe(
      '/brand-assets/logo_thumbnail.svg?v=1'
    );
    expect(images[1].attributes('src')).toBe(
      '/brand-assets/logo_thumbnail_dark.svg?v=1'
    );
    expect(images[0].classes()).toContain('dark:hidden');
    expect(images[1].classes()).toContain('dark:block');
    expect(images.every(image => image.classes().includes('size-5'))).toBe(
      true
    );
  });
  it('preserves a configured brand and busts both URLs on deployment', () => {
    config.value = {
      logoThumbnail: '/custom/mark.svg?brand=clinic',
      gitSha: '1234567890123456',
    };
    const wrapper = mount(Logo);
    expect(
      wrapper.findAll('img').map(image => image.attributes('src'))
    ).toEqual(Array(2).fill('/custom/mark.svg?brand=clinic&v=123456789012'));
  });
  it('reacts to branding updates and keeps the known default dark pair', async () => {
    const wrapper = mount(Logo);
    config.value = {
      logoThumbnail: '/brand-assets/logo_thumbnail.svg',
      appVersion: '2',
    };
    await nextTick();
    expect(wrapper.findAll('img')[1].attributes('src')).toBe(
      '/brand-assets/logo_thumbnail_dark.svg?v=2'
    );
  });
});
