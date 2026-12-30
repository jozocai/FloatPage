// Build the portable Windows x64 ZIP on Windows, macOS or Linux with npm ci && npm run build.
import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { createReadStream, createWriteStream } from 'node:fs';
import { mkdir, mkdtemp, readFile, readdir, rename, rm, writeFile } from 'node:fs/promises';
import http from 'node:http';
import { join, relative, resolve, sep } from 'node:path';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import extract from '@electron-internal/extract-zip';
import { createPackageFromStreams, extractFile } from '@electron/asar';
import { Data, NtExecutable, NtExecutableResource, Resource } from 'resedit';
import yazl from 'yazl';

const root = import.meta.dirname;
const pkg = JSON.parse(await readFile(join(root, 'package.json'), 'utf8'));
const build = resolve(root, '../build');
const output = join(build, `FloatPage-${pkg.version.replace(/\.0$/, '')}-Windows-x64.zip`);
const cache = resolve(process.env.FLOATPAGE_CACHE || join(build, 'electron-cache'));
const electron = pkg.devDependencies.electron;
const filename = `electron-v${electron}-win32-x64.zip`;
// Electron v45.8.3 release SHASUMS256.txt. Verify cached and newly downloaded archives alike.
const expected = 'ecd177071a451c969516cc945187ea1c9dcd5c95804c852081e8d36a994c7600';

async function digest(file) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}

async function electronZip() {
  await mkdir(cache, { recursive: true });
  const file = join(cache, filename);
  try {
    if (await digest(file) === expected) return file;
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
  console.log('Downloading', filename);
  http.setGlobalProxyFromEnv?.();
  const url = `https://github.com/electron/electron/releases/download/v${electron}/${filename}`;
  const response = await fetch(url);
  if (!response.ok) throw new Error(`Electron download failed: HTTP ${response.status}`);
  const part = `${file}.${randomUUID()}.part`;
  try {
    await pipeline(response.body, createWriteStream(part, { flags: 'wx' }));
    assert.equal(await digest(part), expected, 'Electron SHA-256 mismatch');
    await rename(part, file);
  } finally {
    await rm(part, { force: true });
  }
  return file;
}

// A fixed allowlist keeps tests, development tools and local configuration out of the app.
async function packageApp(destination) {
  const files = [
    'main.js', 'core.js', 'preload.js', 'start-preload.js', 'ui.html', 'ui.css', 'ui.js',
    'FloatPage.ico', 'package.json', 'Resources/Start.html', 'Resources/Redirect.html',
  ];
  const streams = [{ type: 'directory', path: 'Resources', unpacked: false }];
  for (const path of files) {
    const source = resolve(root, path.startsWith('Resources/') ? '..' : '.', path);
    const bytes = await readFile(source);
    streams.push({
      type: 'file', path, unpacked: false, stat: { mode: 0o100644, size: bytes.length },
      streamGenerator: () => Readable.from([bytes]),
    });
  }
  await createPackageFromStreams(destination, streams);
  for (const path of files) assert.ok(extractFile(destination, path).length, `Empty file: ${path}`);
}

async function brandRuntime(runtime) {
  const original = join(runtime, 'electron.exe');
  const exe = NtExecutable.from(await readFile(original));
  const resources = NtExecutableResource.from(exe);
  const icon = Data.IconFile.from(await readFile(join(root, 'FloatPage.ico')));
  const [group] = Resource.IconGroupEntry.fromEntries(resources.entries);
  Resource.IconGroupEntry.replaceIconsForResource(
    resources.entries, group.id, group.lang, icon.icons.map(item => item.data)
  );
  const [version] = Resource.VersionInfo.fromEntries(resources.entries);
  const [language] = version.getAvailableLanguages();
  version.setFileVersion(pkg.version + '.0', language.lang);
  version.setProductVersion(pkg.version + '.0', language.lang);
  version.setStringValues(language, {
    CompanyName: pkg.productName, ProductName: pkg.productName,
    FileDescription: pkg.description, InternalName: 'FloatPage.exe', OriginalFilename: 'FloatPage.exe',
    FileVersion: pkg.version, ProductVersion: pkg.version,
  });
  version.outputToResourceEntries(resources.entries);
  resources.outputResource(exe);
  await writeFile(join(runtime, 'FloatPage.exe'), Buffer.from(exe.generate()));
  await rm(original);
}

async function zipRuntime(runtime, destination) {
  const entries = await readdir(runtime, { recursive: true, withFileTypes: true });
  const names = entries.filter(entry => entry.isFile())
    .map(entry => relative(runtime, join(entry.parentPath, entry.name)).split(sep).join('/')).sort();
  for (const name of ['FloatPage.exe', 'resources/app.asar', 'LICENSE', 'LICENSES.chromium.html']) {
    assert.ok(names.includes(name), `Missing runtime file: ${name}`);
  }
  const zip = new yazl.ZipFile();
  zip.on('error', error => zip.outputStream.destroy(error));
  const completed = pipeline(zip.outputStream, createWriteStream(destination));
  for (const name of names) {
    zip.addFile(join(runtime, name), `FloatPage/${name}`, {
      mtime: new Date(2000, 0, 1), forceDosTimestamp: true,
      mode: name.endsWith('.exe') ? 0o100755 : 0o100644,
    });
  }
  zip.end();
  await completed;
}

await mkdir(build, { recursive: true });
const work = await mkdtemp(join(build, '.floatpage-win-'));
try {
  const runtime = join(work, 'FloatPage');
  const archive = join(work, 'release.zip');
  await packageApp(join(work, 'app.asar'));
  await extract(await electronZip(), { dir: runtime });
  assert.equal((await readFile(join(runtime, 'version'), 'utf8')).trim(), electron);
  await rm(join(runtime, 'resources/default_app.asar'));
  await rename(join(work, 'app.asar'), join(runtime, 'resources/app.asar'));
  await brandRuntime(runtime);
  await zipRuntime(runtime, archive);
  await rename(archive, output);
  console.log(output, '\nSHA-256', await digest(output));
} finally {
  await rm(work, { recursive: true, force: true, maxRetries: 3 });
}
