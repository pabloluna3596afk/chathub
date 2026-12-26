import { flushPromises, mount } from '@vue/test-utils';
import Modal from '../Modal.vue';

describe('modal close approval', () => {
  let wrapper;
  let beforeClose;

  beforeEach(() => {
    beforeClose = vi.fn().mockResolvedValue(false);
    wrapper = mount(Modal, { props: { show: true, beforeClose } });
  });
  afterEach(() => wrapper.unmount());

  it.each(['close button', 'Escape', 'backdrop'])(
    'retains the form after rejecting %s and closes only when approved',
    async exit => {
      const dismiss = async () => {
        if (exit === 'close button')
          await wrapper.get('button').trigger('click');
        if (exit === 'Escape') {
          document.dispatchEvent(
            new KeyboardEvent('keydown', {
              code: 'Escape',
              bubbles: true,
              cancelable: true,
            })
          );
        }
        if (exit === 'backdrop') {
          await wrapper.get('.modal-mask').trigger('mousedown');
          const calls = beforeClose.mock.calls.length;
          document.body.dispatchEvent(
            new MouseEvent('mouseup', { bubbles: true })
          );
          expect(beforeClose).toHaveBeenCalledTimes(calls);
          document.body.dispatchEvent(
            new MouseEvent('click', { bubbles: true })
          );
        }
        await flushPromises();
      };
      await dismiss();
      expect(beforeClose).toHaveBeenCalledOnce();
      expect(wrapper.find('.modal-mask').exists()).toBe(true);
      expect(wrapper.emitted('close')).toBeUndefined();
      beforeClose.mockResolvedValue(true);
      await dismiss();
      expect(wrapper.emitted('close')).toHaveLength(1);
      expect(wrapper.find('.modal-mask').exists()).toBe(false);
    }
  );

  it('calls the close listener once after approval', async () => {
    const onClose = vi.fn();
    await wrapper.setProps({ onClose });
    beforeClose.mockResolvedValue(true);
    await wrapper.get('button').trigger('click');
    await flushPromises();
    expect(onClose).toHaveBeenCalledOnce();
  });

  it('still calls the deprecated on-close prop', async () => {
    const onClose = vi.fn();
    const legacy = mount(Modal, {
      props: { show: true, 'on-close': onClose },
    });
    await legacy.get('button').trigger('click');
    await flushPromises();
    expect(onClose).toHaveBeenCalledOnce();
    legacy.unmount();
  });

  it('lets a native confirmation handle Escape without closing the editor behind it', () => {
    const confirmation = document.createElement('dialog');
    confirmation.setAttribute('open', '');
    document.body.appendChild(confirmation);
    document.dispatchEvent(new KeyboardEvent('keydown', { code: 'Escape' }));
    expect(beforeClose).not.toHaveBeenCalled();
    confirmation.remove();
  });
});
