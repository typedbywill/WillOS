'use strict';
// Paleta do Caelestia -> tema do VS Code. Sem dependência da API do VS Code.

const HEX = /^#?[0-9a-f]{6}$/i;

const rgb = (h) => [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));

function mix(a, b, t) {
  const [x, y] = [rgb(a), rgb(b)];
  return x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('');
}

function luminance(h) {
  const [r, g, b] = rgb(h).map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function contrast(a, b) {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** Aproxima `fg` do preto ou do branco até atingir `min` de contraste sobre `bg`. */
function legible(fg, bg, min) {
  const target = contrast('ffffff', bg) > contrast('000000', bg) ? 'ffffff' : '000000';
  let out = fg;
  for (let t = 0.05; contrast(out, bg) < min && t <= 1.001; t += 0.05) out = mix(fg, target, Math.min(t, 1));
  return out;
}

/** Lê o conteúdo de scheme.json; lança erro se estiver incompleto. */
function parseScheme(text) {
  const raw = JSON.parse(text);
  const colours = {};
  for (const [k, v] of Object.entries((raw && raw.colours) || {})) {
    if (typeof v === 'string' && HEX.test(v)) colours[k] = v.replace('#', '').toLowerCase();
  }
  for (const k of ['surface', 'onSurface', 'primary']) {
    if (!colours[k]) throw new Error(`scheme.json sem a cor "${k}"`);
  }
  return { mode: raw.mode === 'light' ? 'light' : 'dark', colours };
}

function buildTheme({ mode, colours: c }) {
  const pick = (...keys) => c[keys.find((k) => c[k])] || c.onSurface;
  const bg = c.surface;
  const fg = c.onSurface;
  const lift = (t) => mix(bg, fg, t);

  const low = c.surfaceContainerLow || lift(0.03);
  const mid = c.surfaceContainer || lift(0.06);
  const high = c.surfaceContainerHigh || lift(0.09);
  const highest = c.surfaceContainerHighest || lift(0.13);
  const border = c.outlineVariant || lift(0.25);

  const primary = c.primary;
  const onPrimary = legible(pick('onPrimary', 'surface'), primary, 4.5);
  const container = c.primaryContainer || mix(bg, primary, 0.35);
  const onContainer = legible(pick('onPrimaryContainer'), container, 4.5);

  // Garante leitura no fundo do editor e nos painéis.
  const text = (h, min = 4.5) => legible(legible(h, bg, min), mid, min);
  const muted = text(pick('onSurfaceVariant', 'outline'));
  const faint = text(pick('outline', 'onSurfaceVariant'), 3);
  const accent = text(primary);
  const error = text(pick('error', 'red'));
  const success = text(pick('success', 'green'));
  const warning = text(pick('yellow', 'peach', 'tertiary'));
  const info = text(pick('blue', 'secondary'));

  const s = {
    comment: text(pick('outline', 'onSurfaceVariant'), 4),
    keyword: text(pick('mauve', 'primary')),
    string: text(pick('green', 'secondary')),
    func: text(pick('blue', 'primary')),
    type: text(pick('yellow', 'tertiary')),
    constant: text(pick('peach', 'tertiary')),
    tag: text(pick('red', 'primary')),
    param: text(pick('maroon', 'secondary')),
    property: text(pick('lavender', 'secondary')),
    operator: text(pick('sky', 'onSurfaceVariant')),
    escape: text(pick('pink', 'tertiary')),
    variable: text(fg),
  };

  const ansi = ['Black', 'Red', 'Green', 'Yellow', 'Blue', 'Magenta', 'Cyan', 'White'];
  const terminal = {};
  ansi.forEach((name, i) => {
    if (c[`term${i}`]) terminal[`terminal.ansi${name}`] = `#${c[`term${i}`]}`;
    if (c[`term${i + 8}`]) terminal[`terminal.ansiBright${name}`] = `#${c[`term${i + 8}`]}`;
  });

  const ui = {
    foreground: fg,
    descriptionForeground: muted,
    disabledForeground: faint,
    errorForeground: error,
    'icon.foreground': muted,
    focusBorder: primary,
    'selection.background': `${primary}55`,
    'widget.border': border,
    'widget.shadow': '00000055',
    'sash.hoverBorder': primary,

    'textLink.foreground': accent,
    'textLink.activeForeground': accent,
    'textPreformat.foreground': accent,
    'textPreformat.background': high,
    'textCodeBlock.background': mid,
    'textBlockQuote.background': low,
    'textBlockQuote.border': primary,

    'button.background': primary,
    'button.foreground': onPrimary,
    'button.hoverBackground': mix(primary, fg, 0.15),
    'button.secondaryBackground': highest,
    'button.secondaryForeground': fg,
    'button.secondaryHoverBackground': mix(highest, fg, 0.1),
    'checkbox.background': high,
    'checkbox.foreground': accent,
    'checkbox.border': border,
    'badge.background': primary,
    'badge.foreground': onPrimary,
    'progressBar.background': primary,

    'input.background': high,
    'input.foreground': fg,
    'input.border': border,
    'input.placeholderForeground': faint,
    'inputOption.activeBackground': container,
    'inputOption.activeForeground': onContainer,
    'inputOption.activeBorder': primary,
    'inputValidation.errorBackground': high,
    'inputValidation.errorBorder': error,
    'inputValidation.warningBackground': high,
    'inputValidation.warningBorder': warning,
    'inputValidation.infoBackground': high,
    'inputValidation.infoBorder': info,
    'dropdown.background': high,
    'dropdown.foreground': fg,
    'dropdown.border': border,

    'scrollbar.shadow': '00000033',
    'scrollbarSlider.background': `${muted}33`,
    'scrollbarSlider.hoverBackground': `${muted}55`,
    'scrollbarSlider.activeBackground': `${primary}88`,

    'list.activeSelectionBackground': container,
    'list.activeSelectionForeground': onContainer,
    'list.activeSelectionIconForeground': onContainer,
    'list.inactiveSelectionBackground': highest,
    'list.inactiveSelectionForeground': fg,
    'list.hoverBackground': high,
    'list.focusOutline': primary,
    'list.highlightForeground': accent,
    'list.focusHighlightForeground': onContainer,
    'list.dropBackground': `${primary}33`,
    'list.errorForeground': error,
    'list.warningForeground': warning,
    'tree.indentGuidesStroke': border,

    'activityBar.background': low,
    'activityBar.foreground': accent,
    'activityBar.inactiveForeground': muted,
    'activityBar.border': low,
    'activityBar.activeBorder': primary,
    'activityBarBadge.background': primary,
    'activityBarBadge.foreground': onPrimary,
    'activityBarTop.foreground': accent,
    'activityBarTop.inactiveForeground': muted,
    'activityBarTop.activeBorder': primary,
    'sideBar.background': low,
    'sideBar.foreground': muted,
    'sideBar.border': low,
    'sideBarTitle.foreground': fg,
    'sideBarSectionHeader.background': low,
    'sideBarSectionHeader.foreground': fg,

    'titleBar.activeBackground': low,
    'titleBar.activeForeground': fg,
    'titleBar.inactiveBackground': low,
    'titleBar.inactiveForeground': faint,
    'titleBar.border': low,
    'commandCenter.background': mid,
    'commandCenter.foreground': muted,
    'commandCenter.border': border,
    'commandCenter.activeBackground': high,
    'commandCenter.activeForeground': fg,
    'menu.background': mid,
    'menu.foreground': fg,
    'menu.selectionBackground': container,
    'menu.selectionForeground': onContainer,
    'menu.separatorBackground': border,
    'menu.border': border,
    'menubar.selectionBackground': high,
    'menubar.selectionForeground': fg,

    'statusBar.background': low,
    'statusBar.foreground': muted,
    'statusBar.border': low,
    'statusBar.noFolderBackground': low,
    'statusBar.debuggingBackground': container,
    'statusBar.debuggingForeground': onContainer,
    'statusBarItem.hoverBackground': high,
    'statusBarItem.remoteBackground': primary,
    'statusBarItem.remoteForeground': onPrimary,
    'statusBarItem.errorBackground': error,
    'statusBarItem.errorForeground': legible(bg, error, 4.5),
    'statusBarItem.warningBackground': warning,
    'statusBarItem.warningForeground': legible(bg, warning, 4.5),

    'editorGroup.border': border,
    'editorGroup.dropBackground': `${primary}22`,
    'editorGroupHeader.tabsBackground': low,
    'editorGroupHeader.noTabsBackground': bg,
    'tab.activeBackground': bg,
    'tab.activeForeground': fg,
    'tab.activeBorderTop': primary,
    'tab.inactiveBackground': low,
    'tab.inactiveForeground': muted,
    'tab.hoverBackground': high,
    'tab.border': low,
    'breadcrumb.background': bg,
    'breadcrumb.foreground': muted,
    'breadcrumb.focusForeground': fg,
    'breadcrumb.activeSelectionForeground': accent,

    'editor.background': bg,
    'editor.foreground': fg,
    'editorCursor.foreground': accent,
    'editorLineNumber.foreground': faint,
    'editorLineNumber.activeForeground': accent,
    'editor.lineHighlightBackground': low,
    'editor.selectionBackground': `${primary}44`,
    'editor.inactiveSelectionBackground': `${primary}22`,
    'editor.selectionHighlightBackground': `${primary}22`,
    'editor.wordHighlightBackground': `${info}22`,
    'editor.wordHighlightStrongBackground': `${info}33`,
    'editor.findMatchBackground': `${warning}55`,
    'editor.findMatchBorder': warning,
    'editor.findMatchHighlightBackground': `${warning}2b`,
    'editorWhitespace.foreground': border,
    'editorIndentGuide.background1': highest,
    'editorIndentGuide.activeBackground1': faint,
    'editorRuler.foreground': highest,
    'editorCodeLens.foreground': faint,
    'editorLink.activeForeground': accent,
    'editorInlayHint.background': mid,
    'editorInlayHint.foreground': muted,
    'editorGhostText.foreground': faint,
    'editorBracketMatch.background': `${primary}33`,
    'editorBracketMatch.border': primary,
    'editorBracketHighlight.foreground1': s.keyword,
    'editorBracketHighlight.foreground2': s.func,
    'editorBracketHighlight.foreground3': s.string,
    'editorBracketHighlight.foreground4': s.constant,
    'editorBracketHighlight.foreground5': s.property,
    'editorBracketHighlight.foreground6': s.operator,
    'editorBracketHighlight.unexpectedBracket.foreground': error,
    'editorError.foreground': error,
    'editorWarning.foreground': warning,
    'editorInfo.foreground': info,
    'editorHint.foreground': success,
    'editorOverviewRuler.border': bg,
    'editorWidget.background': mid,
    'editorWidget.foreground': fg,
    'editorWidget.border': border,
    'editorHoverWidget.background': mid,
    'editorHoverWidget.border': border,
    'editorSuggestWidget.background': mid,
    'editorSuggestWidget.foreground': fg,
    'editorSuggestWidget.border': border,
    'editorSuggestWidget.selectedBackground': container,
    'editorSuggestWidget.selectedForeground': onContainer,
    'editorSuggestWidget.highlightForeground': accent,
    'editorSuggestWidget.focusHighlightForeground': onContainer,
    'editorStickyScroll.background': low,
    'editorStickyScrollHover.background': high,
    'minimap.selectionHighlight': `${primary}88`,
    'minimap.errorHighlight': error,
    'minimap.warningHighlight': warning,

    'editorGutter.addedBackground': success,
    'editorGutter.modifiedBackground': info,
    'editorGutter.deletedBackground': error,
    'diffEditor.insertedTextBackground': `${success}2b`,
    'diffEditor.removedTextBackground': `${error}2b`,
    'diffEditor.insertedLineBackground': `${success}18`,
    'diffEditor.removedLineBackground': `${error}18`,
    'gitDecoration.addedResourceForeground': success,
    'gitDecoration.untrackedResourceForeground': success,
    'gitDecoration.modifiedResourceForeground': info,
    'gitDecoration.deletedResourceForeground': error,
    'gitDecoration.conflictingResourceForeground': warning,
    'gitDecoration.ignoredResourceForeground': faint,

    'peekView.border': primary,
    'peekViewEditor.background': low,
    'peekViewResult.background': mid,
    'peekViewResult.selectionBackground': container,
    'peekViewResult.selectionForeground': onContainer,
    'peekViewTitle.background': mid,
    'peekViewTitleLabel.foreground': fg,
    'peekViewTitleDescription.foreground': muted,

    'panel.background': bg,
    'panel.border': border,
    'panelTitle.activeForeground': fg,
    'panelTitle.activeBorder': primary,
    'panelTitle.inactiveForeground': muted,
    'quickInput.background': mid,
    'quickInput.foreground': fg,
    'quickInputList.focusBackground': container,
    'quickInputList.focusForeground': onContainer,
    'quickInputList.focusIconForeground': onContainer,
    'pickerGroup.border': border,
    'pickerGroup.foreground': accent,
    'keybindingLabel.background': highest,
    'keybindingLabel.foreground': fg,
    'keybindingLabel.border': border,
    'keybindingLabel.bottomBorder': border,
    'notifications.background': mid,
    'notifications.foreground': fg,
    'notifications.border': border,
    'notificationCenterHeader.background': high,
    'notificationsErrorIcon.foreground': error,
    'notificationsWarningIcon.foreground': warning,
    'notificationsInfoIcon.foreground': info,
    'chat.requestBackground': mid,
    'chat.requestBorder': border,

    'terminal.background': bg,
    'terminal.foreground': fg,
    'terminalCursor.foreground': accent,
    'terminal.selectionBackground': `${primary}44`,
  };

  const colors = { ...terminal };
  for (const [k, v] of Object.entries(ui)) colors[k] = `#${v}`;

  const token = (scope, colour, fontStyle) => ({
    scope,
    settings: { ...(colour && { foreground: `#${colour}` }), ...(fontStyle && { fontStyle }) },
  });

  return {
    name: mode === 'light' ? 'Caelestia Light' : 'Caelestia Dark',
    type: mode,
    semanticHighlighting: true,
    colors,
    tokenColors: [
      token(['variable', 'meta.embedded', 'source'], s.variable),
      token(['comment', 'punctuation.definition.comment'], s.comment, 'italic'),
      token(['keyword', 'storage', 'keyword.control', 'keyword.operator.new', 'keyword.operator.expression', 'variable.language.this', 'variable.language.self'], s.keyword),
      token(['keyword.operator', 'punctuation.separator', 'punctuation.accessor'], s.operator),
      token(['punctuation'], muted),
      token(['string', 'punctuation.definition.string', 'markup.inline.raw', 'markup.fenced_code'], s.string),
      token(['constant.character.escape', 'string.regexp', 'punctuation.definition.template-expression', 'punctuation.section.embedded'], s.escape),
      token(['constant', 'constant.numeric', 'constant.language', 'support.constant', 'keyword.other.unit'], s.constant),
      token(['entity.name.function', 'support.function', 'meta.function-call.generic', 'variable.function'], s.func),
      token(['entity.name.type', 'entity.name.class', 'entity.name.namespace', 'entity.other.inherited-class', 'support.type', 'support.class', 'storage.type.java', 'storage.type.cs'], s.type),
      token(['variable.parameter'], s.param, 'italic'),
      token(['variable.other.property', 'variable.other.object.property', 'support.type.property-name', 'meta.object-literal.key', 'entity.other.attribute-name.nix'], s.property),
      token(['entity.name.tag', 'punctuation.definition.tag'], s.tag),
      token(['entity.other.attribute-name'], s.type),
      token(['entity.name.function.decorator', 'meta.decorator', 'punctuation.decorator'], s.escape),
      token(['markup.heading', 'entity.name.section'], accent, 'bold'),
      token(['markup.bold'], null, 'bold'),
      token(['markup.italic'], null, 'italic'),
      token(['markup.underline.link'], s.func, 'underline'),
      token(['markup.quote'], muted, 'italic'),
      token(['markup.inserted'], success),
      token(['markup.deleted'], error),
      token(['markup.changed'], info),
      token(['invalid'], error),
    ],
    semanticTokenColors: {
      function: `#${s.func}`,
      method: `#${s.func}`,
      class: `#${s.type}`,
      interface: `#${s.type}`,
      type: `#${s.type}`,
      enum: `#${s.type}`,
      enumMember: `#${s.constant}`,
      parameter: { foreground: `#${s.param}`, italic: true },
      property: `#${s.property}`,
      'variable.defaultLibrary': `#${s.type}`,
      decorator: `#${s.escape}`,
    },
  };
}

module.exports = { parseScheme, buildTheme, contrast };
