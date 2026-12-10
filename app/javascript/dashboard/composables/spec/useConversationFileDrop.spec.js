import { mount } from '@vue/test-utils';
import { defineComponent, h, ref, nextTick } from 'vue';
import { provideConversationFileDrop } from '../useConversationFileDrop';
import { useConversationRowFileDrop } from '../useConversationRowFileDrop';
import { useFileDragAutoScroll } from '../useFileDragAutoScroll';

describe('file drag between conversations', () => {
  let wrapper;
  let row;
  let context;
  let conversationId;
  let openConversation;

  beforeEach(() => {
    vi.useFakeTimers();
    conversationId = ref(12);
    openConversation = vi.fn();
    const Row = defineComponent({
      setup() {
        row = useConversationRowFileDrop(conversationId, openConversation);
        return () => h('div', { class: 'row' }, [h('span', 'Contact')]);
      },
    });
    wrapper = mount({
      setup() {
        context = provideConversationFileDrop(ref(1));
        return () => h(Row);
      },
    });
  });

  afterEach(() => {
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('highlights only files and opens the hovered conversation once at 700ms', () => {
    const text = {
      dataTransfer: { types: ['text/plain'] },
      preventDefault: vi.fn(),
    };
    row.onFileDragOver(text);
    expect(row.isFileDragOver.value).toBe(false);
    expect(text.preventDefault).not.toHaveBeenCalled();
    const event = {
      dataTransfer: { types: ['Files'] },
      preventDefault: vi.fn(),
    };
    row.onFileDragOver(event);
    expect(row.isFileDragOver.value).toBe(true);
    expect(event.preventDefault).toHaveBeenCalledOnce();
    expect(event.dataTransfer.dropEffect).toBe('copy');
    vi.advanceTimersByTime(699);
    row.onFileDragOver(event);
    expect(openConversation).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(openConversation).toHaveBeenCalledOnce();
    vi.advanceTimersByTime(1400);
    expect(openConversation).toHaveBeenCalledOnce();
  });

  it('keeps hover between children and cancels it when leaving the row', () => {
    row.onFileDragOver({
      dataTransfer: { types: ['Files'] },
      preventDefault: vi.fn(),
    });
    row.onFileDragLeave({
      currentTarget: wrapper.element,
      relatedTarget: wrapper.get('span').element,
    });
    expect(row.isFileDragOver.value).toBe(true);
    row.onFileDragLeave({
      currentTarget: wrapper.element,
      relatedTarget: document.body,
    });
    vi.advanceTimersByTime(700);
    expect(openConversation).not.toHaveBeenCalled();
    expect(row.isFileDragOver.value).toBe(false);
  });

  it('cancels the timer when a virtual row is recycled or unmounted', async () => {
    const event = {
      dataTransfer: { types: ['Files'] },
      preventDefault: vi.fn(),
    };
    row.onFileDragOver(event);
    conversationId.value = 14;
    await nextTick();
    vi.advanceTimersByTime(700);
    expect(openConversation).not.toHaveBeenCalled();
    row.onFileDragOver(event);
    wrapper.unmount();
    vi.advanceTimersByTime(700);
    expect(openConversation).not.toHaveBeenCalled();
  });

  it('preserves the actual files and destination when dropped directly on a row', async () => {
    const file = new File(['pdf'], 'catalogue.pdf', {
      type: 'application/pdf',
    });
    const event = {
      dataTransfer: { types: ['Files'], files: [file] },
      preventDefault: vi.fn(),
      stopPropagation: vi.fn(),
    };
    await row.onFileDrop(event);
    expect(context.pendingDrop.value).toEqual({
      conversationId: 12,
      files: [file],
    });
    expect(context.pendingDrop.value.files[0]).toBe(file);
    expect(openConversation).toHaveBeenCalledOnce();
    expect(event.preventDefault).toHaveBeenCalledOnce();
    expect(event.stopPropagation).toHaveBeenCalledOnce();
    expect(row.isFileDragOver.value).toBe(false);
    vi.advanceTimersByTime(700);
    expect(openConversation).toHaveBeenCalledOnce();
  });

  it('discards files when navigation is cancelled', async () => {
    openConversation.mockResolvedValue({ type: 4 });
    await row.onFileDrop({
      dataTransfer: { types: ['Files'], files: [new File(['x'], 'x.png')] },
      preventDefault: vi.fn(),
      stopPropagation: vi.fn(),
    });
    expect(context.pendingDrop.value).toBeNull();
  });

  it('resets highlight and timer on an external drop or drag cancellation', () => {
    row.onFileDragOver({
      dataTransfer: { types: ['Files'] },
      preventDefault: vi.fn(),
    });
    document.dispatchEvent(new Event('drop'));
    expect(row.isFileDragOver.value).toBe(false);
    vi.advanceTimersByTime(700);
    expect(openConversation).not.toHaveBeenCalled();
  });
});

describe('file drag auto scroll', () => {
  let wrapper;
  let scroll;
  let frame;
  let schedule;
  let cancel;

  beforeEach(() => {
    schedule = vi.fn(callback => {
      frame = callback;
      return 1;
    });
    cancel = vi.fn();
    vi.stubGlobal('requestAnimationFrame', schedule);
    vi.stubGlobal('cancelAnimationFrame', cancel);
    wrapper = mount({
      setup() {
        const list = ref(null);
        scroll = useFileDragAutoScroll(list);
        return () => h('div', { ref: list });
      },
    });
    wrapper.element.getBoundingClientRect = () => ({
      top: 100,
      bottom: 500,
      height: 400,
    });
    wrapper.element.scrollTop = 300;
  });

  afterEach(() => {
    wrapper.unmount();
    vi.unstubAllGlobals();
  });

  it('scrolls both ways and speeds up towards the edge, leaving the middle still', () => {
    const event = {
      dataTransfer: { types: ['Files'] },
      preventDefault: vi.fn(),
      clientY: 300,
    };
    scroll.onFileDragOver(event);
    frame(0);
    frame(20);
    expect(wrapper.element.scrollTop).toBe(300);
    scroll.onFileDragOver({ ...event, clientY: 470 });
    frame(40);
    const halfSpeedDistance = wrapper.element.scrollTop - 300;
    expect(halfSpeedDistance).toBeCloseTo(7.2);
    scroll.onFileDragOver({ ...event, clientY: 500 });
    frame(60);
    expect(wrapper.element.scrollTop - 300 - halfSpeedDistance).toBeCloseTo(
      14.4
    );
    scroll.onFileDragOver({ ...event, clientY: 100 });
    frame(80);
    expect(wrapper.element.scrollTop).toBeCloseTo(300 + halfSpeedDistance);
  });

  it('ignores text drags and stops on leaving, dropping and unmounting', () => {
    scroll.onFileDragOver({ dataTransfer: { types: ['text/plain'] } });
    expect(schedule).not.toHaveBeenCalled();
    const event = {
      dataTransfer: { types: ['Files'] },
      preventDefault: vi.fn(),
      clientY: 490,
    };
    scroll.onFileDragOver(event);
    scroll.onFileDragLeave({
      currentTarget: wrapper.element,
      relatedTarget: document.body,
    });
    expect(cancel).toHaveBeenLastCalledWith(1);
    scroll.onFileDragOver(event);
    document.dispatchEvent(new Event('drop'));
    expect(cancel).toHaveBeenLastCalledWith(1);
    scroll.onFileDragOver(event);
    wrapper.unmount();
    expect(cancel).toHaveBeenLastCalledWith(1);
  });
});
