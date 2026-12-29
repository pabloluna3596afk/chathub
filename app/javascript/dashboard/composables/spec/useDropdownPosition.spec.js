import { nextTick, ref } from 'vue';
import { useDropdownPosition } from 'dashboard/composables/useDropdownPosition';

// Mock @vueuse/core — return reactive refs we can control per test
const mockBounding = () => ({
  top: ref(0),
  bottom: ref(0),
  left: ref(0),
  right: ref(0),
  width: ref(0),
  height: ref(0),
  update: vi.fn(),
});

const triggerBounds = mockBounding();
const dropdownBounds = mockBounding();
const containerBounds = mockBounding();
const winWidth = ref(1024);
const winHeight = ref(768);

vi.mock('@vueuse/core', () => {
  let callCount = 0;
  return {
    // First call = trigger, second = dropdown, third = container (if any)
    useElementBounding: () => {
      callCount += 1;
      if (callCount % 3 === 1) return triggerBounds;
      return callCount % 3 === 2 ? dropdownBounds : containerBounds;
    },
    useWindowSize: () => ({ width: winWidth, height: winHeight }),
  };
});

const setTrigger = ({ top, bottom, left, right }) => {
  triggerBounds.top.value = top;
  triggerBounds.bottom.value = bottom;
  triggerBounds.left.value = left ?? 100;
  triggerBounds.right.value = right ?? 200;
  triggerBounds.height.value = bottom - top;
};

const setDropdown = ({ width, height }) => {
  dropdownBounds.width.value = width ?? 200;
  dropdownBounds.height.value = height;
};

describe('useDropdownPosition', () => {
  beforeEach(() => {
    winWidth.value = 1024;
    winHeight.value = 768;
    document.body.innerHTML = '<div id="app" dir="ltr"></div>';
  });

  it('places an organization menu beside its header', () => {
    setTrigger({ top: 16, bottom: 56, left: 12, right: 216 });
    setDropdown({ height: 150, width: 260 });
    const { fixedPosition } = useDropdownPosition(
      ref(null),
      ref(null),
      ref(true),
      { side: 'inline-end', align: 'start' }
    );
    expect(fixedPosition.value.style.left).toBe('224px');
    expect(fixedPosition.value.style.top).toBe('16px');
  });
  it('centers a reaction bar after the existing reply button', () => {
    setTrigger({ top: 100, bottom: 140, left: 100, right: 200 });
    setDropdown({ height: 40, width: 240 });
    const { fixedPosition } = useDropdownPosition(
      ref(null),
      ref(null),
      ref(true),
      {
        side: 'inline-end',
        align: 'center',
        inlineOffset: 44,
      }
    );
    expect(fixedPosition.value.style.left).toBe('252px');
    expect(fixedPosition.value.style.top).toBe('100px');
  });

  it('puts the reaction bar above when a contact panel consumes the lateral space', () => {
    setTrigger({ top: 100, bottom: 140, left: 100, right: 200 });
    setDropdown({ height: 40, width: 240 });
    containerBounds.left.value = 0;
    containerBounds.right.value = 360;
    const { fixedPosition } = useDropdownPosition(
      ref(null),
      ref(null),
      ref(true),
      {
        side: 'inline-end',
        align: 'center',
        inlineOffset: 44,
        container: ref(document.body),
      }
    );
    expect(fixedPosition.value.style.bottom).toBe('676px');
    expect(fixedPosition.value.style.left).toBe('100px');
  });
  it.each([1100, 1440])(
    'keeps an above reaction bar inside the chat at %i with the contact panel open',
    width => {
      winWidth.value = width;
      setTrigger({ top: 200, bottom: 240, left: 579, right: 700 });
      setDropdown({ height: 40, width: 244 });
      containerBounds.left.value = 400;
      containerBounds.right.value = 717;
      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true),
        {
          side: 'inline-end',
          align: 'center',
          inlineOffset: 44,
          container: ref(document.body),
        }
      );
      const style = fixedPosition.value.style;
      const left = style.left
        ? parseFloat(style.left)
        : width - parseFloat(style.right) - 244;
      const actualWidth = style.maxWidth
        ? Math.min(244, parseFloat(style.maxWidth))
        : 244;
      expect(left).toBeGreaterThanOrEqual(416);
      expect(left + actualWidth).toBeLessThanOrEqual(701);
      expect(style.bottom).toBeDefined();
    }
  );

  it('avoids a contact overlay even when the underlying container stays wide', () => {
    winWidth.value = 1100;
    setTrigger({ top: 600, bottom: 660, left: 680, right: 900 });
    setDropdown({ height: 32, width: 32 });
    containerBounds.left.value = 577;
    containerBounds.right.value = 1077;
    const { fixedPosition } = useDropdownPosition(
      ref(null),
      ref(null),
      ref(true),
      {
        side: 'inline-end',
        align: 'center',
        inlineOffset: 44,
        container: ref(document.body),
        horizontalBounds: ref({ left: 577, right: 717 }),
      }
    );
    const style = fixedPosition.value.style;
    const left = style.left
      ? parseFloat(style.left)
      : 1100 - parseFloat(style.right) - 32;
    expect(left).toBeGreaterThanOrEqual(593);
    expect(left + 32).toBeLessThanOrEqual(701);
    expect(style.bottom).toBeDefined();
  });

  it('places the organization menu below on mobile or without lateral space', () => {
    setTrigger({ top: 16, bottom: 56, left: 12, right: 216 });
    setDropdown({ height: 150, width: 260 });
    winWidth.value = 390;
    const { fixedPosition } = useDropdownPosition(
      ref(null),
      ref(null),
      ref(true),
      { side: 'inline-end', align: 'start' }
    );
    expect(fixedPosition.value.style.top).toBe('64px');
    winWidth.value = 800;
    triggerBounds.right.value = 750;
    expect(fixedPosition.value.style.top).toBe('64px');
  });
  it('mirrors the lateral organization menu in RTL', () => {
    document.querySelector('#app').setAttribute('dir', 'rtl');
    setTrigger({ top: 16, bottom: 56, left: 800, right: 1012 });
    setDropdown({ height: 150, width: 260 });
    const { fixedPosition } = useDropdownPosition(
      ref(null),
      ref(null),
      ref(true),
      { side: 'inline-end' }
    );
    expect(fixedPosition.value.style.right).toBe('232px');
    expect(fixedPosition.value.style.top).toBe('16px');
  });

  describe('verticalClass (relative mode)', () => {
    it('places below when enough space', () => {
      // Trigger at y=100, dropdown 200px tall
      // Space below = 768 - 140 = 628 → fits (628 > 216)
      setTrigger({ top: 100, bottom: 140 });
      setDropdown({ height: 200 });

      const { position } = useDropdownPosition(ref(null), ref(null), ref(true));
      expect(position.value.class).toBe('top-full mt-2');
    });

    it('places above when not enough space below but enough above', () => {
      // Trigger near bottom at y=600
      // Space below = 128 → doesn't fit. Space above = 600 → fits
      setTrigger({ top: 600, bottom: 640 });
      setDropdown({ height: 200 });

      const { position } = useDropdownPosition(ref(null), ref(null), ref(true));
      expect(position.value.class).toBe('bottom-full mb-2');
    });

    it('picks the side with more space when dropdown fits neither', () => {
      // Dropdown 500px tall, won't fit above (300) or below (428)
      // Below has more room → stays below
      setTrigger({ top: 300, bottom: 340 });
      setDropdown({ height: 500 });

      const { position } = useDropdownPosition(ref(null), ref(null), ref(true));
      expect(position.value.class).toBe('top-full mt-2');
    });

    it('picks above when above has more space and neither fits', () => {
      // Dropdown 600px tall, won't fit above (500) or below (228)
      // Above has more room → flips above
      setTrigger({ top: 500, bottom: 540 });
      setDropdown({ height: 600 });

      const { position } = useDropdownPosition(ref(null), ref(null), ref(true));
      expect(position.value.class).toBe('bottom-full mb-2');
    });

    it('returns default when disabled', () => {
      setTrigger({ top: 700, bottom: 740 });
      setDropdown({ height: 200 });

      const { position } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(false)
      );
      expect(position.value.class).toBe('top-full mt-2');
      expect(position.value.style).toEqual({});
    });
  });

  describe('fixedPosition', () => {
    it('prefers above for list actions when there is room on both sides', () => {
      setTrigger({ top: 300, bottom: 344 });
      setDropdown({ height: 88, width: 224 });
      const { fixedPosition, position } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true),
        { side: 'top' }
      );
      expect(position.value.class).toBe('bottom-full mb-2');
      expect(fixedPosition.value.style.bottom).toBe('476px');
      expect(fixedPosition.value.style.top).toBeUndefined();
    });

    it('falls below when the preferred top side has insufficient room', () => {
      setTrigger({ top: 30, bottom: 74 });
      setDropdown({ height: 88, width: 224 });
      const { fixedPosition, position } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true),
        { side: 'top' }
      );
      expect(position.value.class).toBe('top-full mt-2');
      expect(fixedPosition.value.style.top).toBe('82px');
      expect(fixedPosition.value.style.bottom).toBeUndefined();
    });

    it('places below with correct top and maxHeight', () => {
      // Trigger at y=140, space below = 628
      // top = 140 + 8(gap) = 148
      // maxHeight = 628 - 8(gap) - 16(margin) = 604
      setTrigger({ top: 100, bottom: 140 });
      setDropdown({ height: 200, width: 200 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );

      expect(fixedPosition.value.style.top).toBe('148px');
      expect(fixedPosition.value.style.bottom).toBeUndefined();
      expect(fixedPosition.value.style.maxHeight).toBe('604px');
    });

    it('flips above with correct bottom and maxHeight', () => {
      // Trigger near bottom at y=650, space below = 78 → doesn't fit
      // Flips above: bottom = 768 - 650 + 8 = 126
      // maxHeight = 650 - 8 - 16 = 626
      setTrigger({ top: 650, bottom: 690 });
      setDropdown({ height: 200, width: 200 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );

      expect(fixedPosition.value.style.bottom).toBe('126px');
      expect(fixedPosition.value.style.top).toBeUndefined();
      expect(fixedPosition.value.style.maxHeight).toBe('626px');
    });

    it('constrains maxHeight to available space on short viewports', () => {
      // Short viewport (400px), trigger in the middle, dropdown 500px tall
      // Neither side fits → above (200) > below (160) → places above
      // maxHeight capped to 200 - 8 - 16 = 176
      winHeight.value = 400;
      setTrigger({ top: 200, bottom: 240 });
      setDropdown({ height: 500, width: 200 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );

      expect(fixedPosition.value.style.bottom).toBeDefined();
      expect(fixedPosition.value.style.maxHeight).toBe('176px');
    });

    it('flips above when the content grows without lockPlacement', () => {
      // Space below = 768 - 540 = 228. A 100px card fits below, a 300px one does not.
      setTrigger({ top: 500, bottom: 540 });
      setDropdown({ height: 100, width: 200 });

      const { fixedPosition, updatePosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );
      updatePosition();
      setDropdown({ height: 300, width: 200 });

      expect(fixedPosition.value.style.bottom).toBeDefined();
    });

    it('keeps the side chosen at updatePosition when lockPlacement is set', () => {
      setTrigger({ top: 500, bottom: 540 });
      setDropdown({ height: 100, width: 200 });

      const { fixedPosition, updatePosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true),
        { lockPlacement: true }
      );
      updatePosition();
      setDropdown({ height: 300, width: 200 });

      expect(fixedPosition.value.style.top).toBe('548px');
      expect(fixedPosition.value.style.bottom).toBeUndefined();
    });

    it('keeps maxHeight valid when the anchor is at the viewport edge', () => {
      winHeight.value = 60;
      setTrigger({ top: 20, bottom: 40 });
      setDropdown({ height: 500, width: 200 });
      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );

      expect(fixedPosition.value.style.maxHeight).toBe('0px');
    });

    it('flips above after async content grows beyond the available space', () => {
      winHeight.value = 768;
      setTrigger({ top: 650, bottom: 690 });
      setDropdown({ height: 180, width: 300 });
      const popover = ref({
        querySelector: () => ({ scrollHeight: 500 }),
      });
      const { fixedPosition, updatePosition } = useDropdownPosition(
        ref(null),
        popover,
        ref(true),
        { measureNaturalHeight: true }
      );
      updatePosition();

      expect(fixedPosition.value.style.bottom).toBe('126px');
      expect(fixedPosition.value.style.top).toBeUndefined();
      expect(fixedPosition.value.style.maxHeight).toBe('626px');
    });

    it('chooses the side again after closing and reopening with lockPlacement', async () => {
      setTrigger({ top: 500, bottom: 540 });
      setDropdown({ height: 100, width: 200 });
      const enabled = ref(true);
      const { fixedPosition, updatePosition } = useDropdownPosition(
        ref(null),
        ref(null),
        enabled,
        { lockPlacement: true }
      );
      updatePosition();
      enabled.value = false;
      await nextTick();
      setDropdown({ height: 300, width: 200 });
      enabled.value = true;
      await nextTick();

      expect(fixedPosition.value.style.bottom).toBeDefined();
    });

    it('returns defaults when disabled', () => {
      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(false)
      );
      expect(fixedPosition.value.class).toBe('fixed z-[9999]');
      expect(fixedPosition.value.style).toEqual({});
    });
  });

  describe('horizontal positioning (fixedPosition)', () => {
    it('anchors to the right edge by default (align=end, LTR)', () => {
      // align=end + LTR → anchorLeft=false → uses style.right
      // right = 1024 - 900 = 124
      setTrigger({ top: 100, bottom: 140, left: 800, right: 900 });
      setDropdown({ height: 100, width: 200 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );

      expect(fixedPosition.value.style.right).toBe('124px');
    });

    it('anchors to the left edge when align=start (LTR)', () => {
      // align=start + LTR → anchorLeft=true → uses style.left
      setTrigger({ top: 100, bottom: 140, left: 100, right: 200 });
      setDropdown({ height: 100, width: 200 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true),
        { align: 'start' }
      );

      expect(fixedPosition.value.style.left).toBe('100px');
    });

    it('shifts left when dropdown overflows right edge', () => {
      // Trigger at x=900, dropdown 300px wide → 900+300=1200 > 1024
      // Falls back to right: 16px (margin)
      setTrigger({ top: 100, bottom: 140, left: 900, right: 1000 });
      setDropdown({ height: 100, width: 300 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true),
        { align: 'start' }
      );

      expect(fixedPosition.value.style.right).toBe('16px');
    });
  });

  describe('RTL', () => {
    beforeEach(() => {
      document.body.innerHTML = '<div id="app" dir="rtl"></div>';
    });

    it('flips anchor direction in RTL (align=end anchors left)', () => {
      // align=end + RTL → anchorLeft=true → uses style.left
      setTrigger({ top: 100, bottom: 140, left: 100, right: 200 });
      setDropdown({ height: 100, width: 200 });

      const { fixedPosition } = useDropdownPosition(
        ref(null),
        ref(null),
        ref(true)
      );

      expect(fixedPosition.value.style.left).toBe('100px');
    });
  });
});
