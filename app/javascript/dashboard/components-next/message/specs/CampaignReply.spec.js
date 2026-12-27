import { mount } from '@vue/test-utils';
import CampaignReply from '../CampaignReply.vue';
import WhatsappTemplateContent from '../bubbles/WhatsappTemplateContent.vue';

const reply = {
  kind: 'confirmed',
  title: 'December offers',
  content: 'Hello, our seasonal offers.',
  template: {
    name: 'offers',
    header: { text: 'December' },
    buttons: [{ type: 'QUICK_REPLY', text: 'Interested' }],
  },
  attachments: [],
};
describe('campaign context inside a contact reply', () => {
  it.each(['confirmed', 'possible'])(
    'shows the %s reference and reuses the full template component',
    kind => {
      const wrapper = mount(CampaignReply, {
        props: { reply: { ...reply, kind } },
        global: { stubs: { FormattedContent: true, AttachmentChips: true } },
      });
      const summary = wrapper.get('summary');
      expect(summary.text()).toContain(reply.title);
      expect(summary.text()).toContain(reply.content);
      expect(summary.classes()).toContain(
        kind === 'possible' ? 'bg-n-slate-3' : 'bg-n-blue-2'
      );
      if (kind === 'possible') {
        expect(summary.text()).toContain(
          'CONVERSATION.CAMPAIGN_REPLY.POSSIBLE December offers'
        );
      }
      expect(
        summary.text().includes('CONVERSATION.CAMPAIGN_REPLY.POSSIBLE')
      ).toBe(kind === 'possible');
      expect(
        wrapper.getComponent(WhatsappTemplateContent).props('template')
      ).toEqual(reply.template);
      expect(wrapper.find('a, button').exists()).toBe(false);
      expect(wrapper.get('details').attributes('open')).toBeUndefined();
      expect(wrapper.get('summary .line-clamp-2').text()).toBe(reply.content);
    }
  );
});
