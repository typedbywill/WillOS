'use strict';
const fs = require('fs');
const path = require('path');
const { buildTheme } = require('../src/theme');
for (const [mode, scheme] of Object.entries(require('./palettes'))) {
  fs.writeFileSync(path.join(__dirname, '..', 'themes', `caelestia-${mode}.json`), JSON.stringify(buildTheme(scheme), null, 2));
}
