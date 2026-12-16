import { spawnSync } from 'child_process';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import sampleManifest from '../../sample/package.json';

const script = path.join(__dirname, '..', '..', 'scripts', 'sample-install.sh');

const header = '# yarn lockfile v1\n\n';

const isNumber = `is-number@^7.0.0:
  version "7.0.0"
  resolved "https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz#aaaa"
`;

const library = (
  version: string,
  hash: string
) => `"react-native-mparticle@file:../react-native-mparticle-latest.tgz":
  version "${version}"
  resolved "file:../react-native-mparticle-latest.tgz#${hash}"
`;

const leftPad = `left-pad@^1.3.0:
  version "1.3.0"
  resolved "https://registry.npmjs.org/left-pad/-/left-pad-1.3.0.tgz#bbbb"
`;

const lockfile = (...entries: string[]) => header + entries.join('\n');

const committed = lockfile(isNumber, library('1.0.0', '1111'), leftPad);

function runInstall(resolved: string) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'sample-install-'));
  try {
    fs.mkdirSync(path.join(dir, 'scripts'));
    fs.mkdirSync(path.join(dir, 'sample'));
    fs.mkdirSync(path.join(dir, 'bin'));
    fs.copyFileSync(script, path.join(dir, 'scripts', 'sample-install.sh'));
    fs.writeFileSync(path.join(dir, 'sample', 'yarn.lock'), committed);
    fs.writeFileSync(path.join(dir, 'resolved.lock'), resolved);
    fs.writeFileSync(
      path.join(dir, 'bin', 'yarn'),
      `#!/bin/bash\ncp "${path.join(dir, 'resolved.lock')}" yarn.lock\n`,
      { mode: 0o755 }
    );
    return spawnSync('bash', [path.join(dir, 'scripts', 'sample-install.sh')], {
      encoding: 'utf-8',
      env: {
        ...process.env,
        PATH: `${path.join(dir, 'bin')}:${process.env.PATH}`,
      },
    });
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

it.each([
  '@react-native/babel-preset',
  '@react-native/eslint-config',
  '@react-native/metro-config',
  '@react-native/typescript-config',
] as const)('pins %s to the sample React Native version', dependency => {
  expect(sampleManifest.devDependencies[dependency]).toBe(
    sampleManifest.dependencies['react-native']
  );
});

it('accepts a lockfile whose only change is the regenerated library entry', () => {
  const result = runInstall(
    lockfile(isNumber, library('1.0.1', '2222'), leftPad)
  );

  expect(result.stderr).toBe('');
  expect(result.status).toBe(0);
});

it('rejects a lockfile that drops an unrelated entry', () => {
  const result = runInstall(lockfile(isNumber, library('1.0.0', '1111')));

  expect(result.status).toBe(1);
  expect(result.stderr).toContain(
    'sample/yarn.lock does not match sample/package.json.'
  );
  expect(result.stdout).toContain('-left-pad@^1.3.0:');
});

it('rejects a lockfile that changes an unrelated entry', () => {
  const result = runInstall(
    lockfile(
      isNumber.replace(/7\.0\.0/g, '7.0.1'),
      library('1.0.0', '1111'),
      leftPad
    )
  );

  expect(result.status).toBe(1);
  expect(result.stderr).toContain(
    'sample/yarn.lock does not match sample/package.json.'
  );
  expect(result.stdout).toContain('-  version "7.0.0"');
  expect(result.stdout).toContain('+  version "7.0.1"');
});
