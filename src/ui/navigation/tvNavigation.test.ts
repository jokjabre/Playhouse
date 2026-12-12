import assert from 'node:assert/strict';
import test from 'node:test';
import {
  findNextFocusable,
  isBackKey,
  isSelectKey,
  isTextInputElement,
  type RectLike,
} from './tvNavigation';

function rect(left: number, top: number, width = 100, height = 44): RectLike {
  return { left, top, width, height, right: left + width, bottom: top + height };
}

test('findNextFocusable navigates a 2x2 grid in all four directions', () => {
  const tl = { item: 'tl', rect: rect(0, 0) };
  const tr = { item: 'tr', rect: rect(120, 0) };
  const bl = { item: 'bl', rect: rect(0, 60) };
  const br = { item: 'br', rect: rect(120, 60) };
  const all = [tl, tr, bl, br];

  assert.equal(findNextFocusable(tl.rect, all.filter((c) => c !== tl), 'right'), 'tr');
  assert.equal(findNextFocusable(tl.rect, all.filter((c) => c !== tl), 'down'), 'bl');
  assert.equal(findNextFocusable(br.rect, all.filter((c) => c !== br), 'left'), 'bl');
  assert.equal(findNextFocusable(br.rect, all.filter((c) => c !== br), 'up'), 'tr');
});

test('findNextFocusable prefers aligned column over closer diagonal candidate', () => {
  const current = rect(120, 0, 100, 44);
  const closerDiagonal = { item: 'diagonal', rect: rect(0, 50, 100, 44) };
  const alignedBelow = { item: 'aligned', rect: rect(120, 80, 100, 44) };

  assert.equal(
    findNextFocusable(current, [closerDiagonal, alignedBelow], 'down'),
    'aligned',
  );
});

test('findNextFocusable returns null at boundaries', () => {
  const topLeft = rect(0, 0);
  const rightNeighbor = { item: 'right', rect: rect(120, 0) };
  const bottomNeighbor = { item: 'bottom', rect: rect(0, 60) };

  assert.equal(findNextFocusable(topLeft, [rightNeighbor, bottomNeighbor], 'up'), null);
  assert.equal(findNextFocusable(topLeft, [rightNeighbor, bottomNeighbor], 'left'), null);
});

test('isTextInputElement distinguishes text inputs from range sliders and buttons', () => {
  assert.equal(isTextInputElement({ tagName: 'TEXTAREA' } as unknown as Element), true);
  assert.equal(
    isTextInputElement({ tagName: 'INPUT', type: 'text' } as unknown as Element),
    true,
  );
  assert.equal(
    isTextInputElement({ tagName: 'INPUT', type: 'range' } as unknown as Element),
    false,
  );
  assert.equal(
    isTextInputElement({ tagName: 'BUTTON', type: 'button' } as unknown as Element),
    false,
  );
  assert.equal(isTextInputElement(null), false);
});

test('isBackKey and isSelectKey match standard and TV remote key events', () => {
  assert.equal(
    isBackKey({ code: 'Escape', key: 'Escape', keyCode: 27, target: null } as unknown as KeyboardEvent),
    true,
  );
  assert.equal(
    isBackKey({ code: '', key: 'XF86Back', keyCode: 461, target: null } as unknown as KeyboardEvent),
    true,
  );
  assert.equal(
    isBackKey({
      code: 'Backspace',
      key: 'Backspace',
      keyCode: 8,
      target: { tagName: 'INPUT', type: 'text' },
    } as unknown as KeyboardEvent),
    false,
  );
  assert.equal(
    isBackKey({
      code: 'Backspace',
      key: 'Backspace',
      keyCode: 8,
      target: { tagName: 'BUTTON' },
    } as unknown as KeyboardEvent),
    true,
  );

  assert.equal(
    isSelectKey({ code: 'Enter', key: 'Enter', keyCode: 13 } as unknown as KeyboardEvent),
    true,
  );
  assert.equal(
    isSelectKey({ code: '', key: 'Select', keyCode: 23 } as unknown as KeyboardEvent),
    true,
  );
});
