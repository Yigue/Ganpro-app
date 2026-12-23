const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {createHash} = require('node:crypto');
const {createRequire} = require('node:module');
const tar = require('tar');
const expoRequire = createRequire(require.resolve('expo/package.json'));
const cli = path.dirname(expoRequire.resolve('@expo/cli/package.json'));
const {extractNpmTarballAsync} = require(path.join(cli, 'build/src/utils/npm.js'));

async function check() {
  // Expo and xcode still load plist through CommonJS; Node 22 must support the patched ESM release.
  const plist = require('plist');
  const simplePlist = require('simple-plist');
  const settings = {CFBundleName:'GanproPrueba', Enabled:true, Count:2, Modes:['scan','batch']};
  assert.deepEqual(plist.parse(plist.build(settings)), settings);
  assert.deepEqual(simplePlist.parse(simplePlist.stringify(settings)), settings);
  const cache = path.resolve('node_modules/.cache');
  fs.mkdirSync(cache, {recursive:true});
  const root = fs.mkdtempSync(path.join(cache, 'template-check-'));
  try {
    const source = path.join(root, 'source');
    fs.mkdirSync(path.join(source, 'package/android'), {recursive:true});
    for (const [file, text] of [['keep.txt','kept'], ['drop.txt','other'], ['gitignore','build/'], ['android/HelloWorld.txt','template']]) {
      fs.writeFileSync(path.join(source, 'package', file), text);
    }
    const archive = path.join(root, 'template.tgz');
    await tar.create({file:archive,cwd:source,gzip:true}, ['package']);
    const hash = await extractNpmTarballAsync(fs.createReadStream(archive), {cwd:path.join(root,'full'),name:'GanproPrueba'});
    assert.equal(hash, createHash('md5').update(fs.readFileSync(archive)).digest('hex'));
    assert.equal(fs.readFileSync(path.join(root,'full/.gitignore'),'utf8'), 'build/');
    assert.equal(fs.readFileSync(path.join(root,'full/android/ganproprueba.txt'),'utf8'), 'template');
    await extractNpmTarballAsync(fs.createReadStream(archive), {cwd:path.join(root,'selected'),fileList:['package/keep.txt']});
    assert.equal(fs.readFileSync(path.join(root,'selected/keep.txt'),'utf8'), 'kept');
    assert(!fs.existsSync(path.join(root,'selected/drop.txt')));
    const {Readable} = require('node:stream');
    await assert.rejects(extractNpmTarballAsync(Readable.from([Buffer.from('not a tar archive')]), {cwd:path.join(root,'invalid')}));
    console.log('Native template streaming, checksum, renaming, selection and invalid archive rejection verified');
  } finally {
    fs.rmSync(root, {recursive:true,force:true});
  }
}
check().catch(error => {console.error(error.message); process.exitCode = 1;});
