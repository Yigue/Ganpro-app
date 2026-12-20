const assert = require('node:assert/strict');
const {readFileSync} = require('node:fs');
const path = require('node:path');
const {createRequire} = require('node:module');
const {imageSize} = require('image-size');

// Both Metro copies must retain dimensions after the image parser security update.
const expoRequire = createRequire(require.resolve('@expo/metro/package.json'));
const engines = [['React Native', require('metro/private/Assets')], ['Expo', expoRequire('metro/private/Assets')]];
async function check() {
  for (const [name, metro] of engines) {
    for (const file of ['assets/icon.png', 'assets/splash.png']) {
      const absolute = path.resolve(file);
      const expected = imageSize(readFileSync(absolute));
      const result = await metro.getAssetData(absolute, 'assets', [], 'android', '/assets');
      assert.equal(result.width, expected.width);
      assert.equal(result.height, expected.height);
    }
    const other = await metro.getAssetData(path.resolve('package.json'), '', [], 'android', '/assets');
    assert.equal(other.width, undefined);
    assert.equal(other.height, undefined);
    console.log(`${name}: icon, splash and non-image assets verified`);
  }
}
check().catch(error => {console.error(error.message); process.exitCode = 1;});
