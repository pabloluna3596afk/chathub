import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import SaleMessagePreview from '../SaleMessagePreview.vue';
import en from 'dashboard/i18n/locale/en';

describe('sale last public message', () => {
  it.each([
    ['contact', 'Customer', null],
    ['agent', 'Ana', null],
    ['ai', 'AI', 'audio'],
    ['contact', 'Customer', 'image'],
    ['contact', 'Customer', 'file'],
  ])(
    'names the %s author and %s preview with %s',
    (author, label, fileType) => {
      const wrapper = mount(SaleMessagePreview, {
        props: {
          message: {
            author,
            authorName: 'Ana',
            content: fileType ? null : 'A long public message',
            attachments: fileType ? [{ fileType }] : [],
          },
        },
        global: {
          plugins: [
            createI18n({ legacy: false, locale: 'en', messages: { en } }),
          ],
        },
      });
      expect(wrapper.text()).toContain(label);
      expect(wrapper.get('[data-message-preview]').classes()).toContain(
        'line-clamp-3'
      );
      if (fileType)
        expect(wrapper.find('[class*="i-lucide-"]').exists()).toBe(true);
      else expect(wrapper.text()).toContain('A long public message');
      expect(wrapper.text()).not.toContain('{}');
    }
  );
});
