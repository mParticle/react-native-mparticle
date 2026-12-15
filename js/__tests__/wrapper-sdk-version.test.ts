import * as fs from 'fs';
import * as path from 'path';

/**
 * The iOS bridge reports this package's version to mParticle as the wrapper SDK version, which the Rokt kit
 * sends on every Rokt request. It is a literal that scripts/bump-version.sh writes, so it must match package.json.
 */
const root = path.join(__dirname, '..', '..');

it('reports the package version as the iOS wrapper SDK version', () => {
  const { version } = JSON.parse(
    fs.readFileSync(path.join(root, 'package.json'), 'utf-8')
  );
  const bridge = fs.readFileSync(
    path.join(root, 'ios', 'RNMParticle', 'RNMPRokt.mm'),
    'utf-8'
  );

  const declared = bridge.match(
    /^static NSString \*const RNMParticleWrapperSdkVersion = @"([^"]*)";$/m
  );

  expect(declared?.[1]).toBe(version);
  expect(bridge).not.toContain('MPWrapperSdkReactNative version:@""');
});
