'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { parseScheme, buildTheme, contrast } = require('../src/theme');
const palettes = require('../scripts/palettes');

const schemes = { ...palettes, minima: { mode: 'dark', colours: { surface: '101010', onSurface: 'eeeeee', primary: '303060' } } };

for (const [name, scheme] of Object.entries(schemes)) {
  test(`${name}: cores válidas e legíveis`, () => {
    const t = buildTheme(scheme);
    for (const [k, v] of Object.entries(t.colors)) assert.match(v, /^#[0-9a-f]{6}([0-9a-f]{2})?$/, k);
    const bg = t.colors['editor.background'].slice(1);
    for (const { scope, settings } of t.tokenColors) {
      if (settings.foreground) assert.ok(contrast(settings.foreground.slice(1), bg) >= 4, `${scope}: ${settings.foreground}`);
    }
    for (const w of ['button', 'badge', 'list.activeSelection']) {
      const [b, f] = w.includes('.') ? [`${w}Background`, `${w}Foreground`] : [`${w}.background`, `${w}.foreground`];
      assert.ok(contrast(t.colors[b].slice(1), t.colors[f].slice(1)) >= 4.5, w);
    }
  });
}

test('rejeita scheme.json incompleto ou pela metade', () => {
  assert.throws(() => parseScheme('{"colours":{"surf'));
  assert.throws(() => parseScheme('{"colours":{}}'));
  assert.throws(() => parseScheme('null'));
});
