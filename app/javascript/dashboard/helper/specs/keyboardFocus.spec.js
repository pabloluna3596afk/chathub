import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { initKeyboardFocus } from '../keyboardFocus';

const mode = () => document.documentElement.getAttribute('data-input-modality');
const press = (target, key, init = {}) =>
  target.dispatchEvent(
    new KeyboardEvent('keydown', { key, bubbles: true, ...init })
  );

describe('keyboardFocus', () => {
  let stop;
  beforeEach(() => {
    document.body.innerHTML =
      '<button id="b">Open</button><input id="t" type="text"><ul role="menu"><li role="menuitem" tabindex="0" id="m"></li></ul>';
    stop = initKeyboardFocus();
  });
  afterEach(() => {
    stop();
    document.body.innerHTML = '';
  });

  it('shows no ring by default and after a mouse click that opens and closes a dialog', () => {
    expect(mode()).toBe('pointer');
    const button = document.getElementById('b');
    button.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
    button.click();
    button.focus();
    expect(mode()).toBe('pointer');
  });

  it('turns on with Tab and Shift+Tab, off with a click, touch or pointer', () => {
    const button = document.getElementById('b');
    press(button, 'Tab');
    expect(mode()).toBe('keyboard');
    button.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
    expect(mode()).toBe('pointer');
    press(button, 'Tab', { shiftKey: true });
    expect(mode()).toBe('keyboard');
    button.dispatchEvent(new Event('touchstart', { bubbles: true }));
    expect(mode()).toBe('pointer');
    press(button, 'Tab');
    button.dispatchEvent(new Event('pointerdown', { bubbles: true }));
    expect(mode()).toBe('pointer');
  });

  it('turns on with arrows, Home and End in a menu', () => {
    ['ArrowDown', 'ArrowUp', 'ArrowLeft', 'ArrowRight', 'Home', 'End'].forEach(
      key => {
        stop();
        stop = initKeyboardFocus();
        press(document.getElementById('m'), key);
        expect(mode()).toBe('keyboard');
      }
    );
  });

  it('counts opening something with Enter, Space or a shortcut as keyboard use', () => {
    ['Enter', ' ', 'k', 'ArrowDown'].forEach(key => {
      stop();
      stop = initKeyboardFocus();
      press(document.getElementById('b'), key);
      expect(mode()).toBe('keyboard');
    });
    stop();
    stop = initKeyboardFocus();
    press(document.body, 'k', { ctrlKey: true });
    expect(mode()).toBe('keyboard');
  });

  it('is not turned on by typing in a text field, Escape, modifiers or the mouse', () => {
    const input = document.getElementById('t');
    ['a', 'Enter', ' ', 'Backspace', 'ArrowLeft', 'Home'].forEach(key =>
      press(input, key)
    );
    ['Escape', 'Shift', 'Control'].forEach(key =>
      press(document.getElementById('b'), key)
    );
    press(document.getElementById('b'), 'Tab', { ctrlKey: true });
    document
      .getElementById('b')
      .dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
    expect(mode()).toBe('pointer');
  });

  it('does not turn the ring off on Escape while the keyboard is in use', () => {
    const button = document.getElementById('b');
    press(button, 'Tab');
    press(button, 'Escape');
    expect(mode()).toBe('keyboard');
  });

  it('keeps the ring while the keyboard keeps being used and cleans up', () => {
    const button = document.getElementById('b');
    press(button, 'Tab');
    press(button, 'Enter');
    press(button, 'Escape');
    expect(mode()).toBe('keyboard');
    stop();
    expect(mode()).toBeNull();
    press(button, 'Tab');
    expect(mode()).toBeNull();
  });
});
