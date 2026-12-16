import {
  ConfigPlugin,
  withAppDelegate,
  withDangerousMod,
} from '@expo/config-plugins';
import { mergeContents } from '@expo/config-plugins/build/utils/generateCode';
import { MParticlePluginProps } from './withMParticle';
import { getCustomBaseUrl } from './customBaseUrl';
import { getIosCertificates } from './iosCertificates';
import * as fs from 'fs';
import * as path from 'path';

// Tag used for mergeContents to identify code blocks added by this plugin
const MPARTICLE_TAG = 'react-native-mparticle';

/**
 * Get the mParticle log level for iOS (Swift syntax)
 */
function getSwiftLogLevel(
  logLevel?: MParticlePluginProps['logLevel']
): string | null {
  switch (logLevel) {
    case 'none':
      return '.none';
    case 'error':
      return '.error';
    case 'warning':
      return '.warning';
    case 'debug':
      return '.debug';
    case 'verbose':
      return '.verbose';
    default:
      return null;
  }
}

/**
 * Get the mParticle environment for iOS (Swift syntax)
 */
function getSwiftEnvironment(
  environment?: MParticlePluginProps['environment']
): string | null {
  switch (environment) {
    case 'development':
      return '.development';
    case 'production':
      return '.production';
    case 'autoDetect':
      return '.autoDetect';
    default:
      return null;
  }
}

/**
 * Get the mParticle log level for iOS (Objective-C syntax)
 */
function getObjcLogLevel(
  logLevel?: MParticlePluginProps['logLevel']
): string | null {
  switch (logLevel) {
    case 'none':
      return 'MPILogLevelNone';
    case 'error':
      return 'MPILogLevelError';
    case 'warning':
      return 'MPILogLevelWarning';
    case 'debug':
      return 'MPILogLevelDebug';
    case 'verbose':
      return 'MPILogLevelVerbose';
    default:
      return null;
  }
}

/**
 * Get the mParticle environment for iOS (Objective-C syntax)
 */
function getObjcEnvironment(
  environment?: MParticlePluginProps['environment']
): string | null {
  switch (environment) {
    case 'development':
      return 'MPEnvironmentDevelopment';
    case 'production':
      return 'MPEnvironmentProduction';
    case 'autoDetect':
      return 'MPEnvironmentAutoDetect';
    default:
      return null;
  }
}

/**
 * Generate mParticle initialization code for Swift AppDelegate. Exported for tests.
 */
export function generateSwiftInitCode(props: MParticlePluginProps): string {
  const {
    iosApiKey,
    iosApiSecret,
    logLevel,
    environment,
    useEmptyIdentifyRequest = true,
    dataPlanId,
    dataPlanVersion,
  } = props;

  const lines: string[] = [
    '// mParticle SDK initialization',
    `let mParticleOptions = MParticleOptions(key: "${iosApiKey}", secret: "${iosApiSecret}")`,
  ];

  const swiftLogLevel = getSwiftLogLevel(logLevel);
  if (swiftLogLevel) {
    lines.push(`mParticleOptions.logLevel = ${swiftLogLevel}`);
  }

  const swiftEnvironment = getSwiftEnvironment(environment);
  if (swiftEnvironment) {
    lines.push(`mParticleOptions.environment = ${swiftEnvironment}`);
  }

  if (dataPlanId) {
    lines.push(`mParticleOptions.dataPlanId = "${dataPlanId}"`);
    if (dataPlanVersion) {
      lines.push(
        `mParticleOptions.dataPlanVersion = ${dataPlanVersion} as NSNumber`
      );
    }
  }

  if (useEmptyIdentifyRequest) {
    lines.push('let identifyRequest = MPIdentityApiRequest.withEmptyUser()');
    lines.push('mParticleOptions.identifyRequest = identifyRequest');
  }

  const customBaseUrl = getCustomBaseUrl(props);
  const pinningDisabled = props.pinningDisabled === true;
  const certificates = getIosCertificates(props);
  if (customBaseUrl || pinningDisabled || certificates.length > 0) {
    lines.push('let networkOptions = MPNetworkOptions()');
    if (customBaseUrl) {
      lines.push(
        `networkOptions.customBaseURL = URL(string: ${JSON.stringify(
          customBaseUrl
        )})`
      );
    }
    if (pinningDisabled) {
      lines.push('networkOptions.pinningDisabledInDevelopment = true');
    }
    if (certificates.length > 0) {
      lines.push(
        `networkOptions.certificates = [${certificates
          .map(certificate => `"${certificate}"`)
          .join(', ')}].compactMap { Data(base64Encoded: $0) }`
      );
    }
    lines.push('mParticleOptions.networkOptions = networkOptions');
  }

  lines.push('MParticle.sharedInstance().start(with: mParticleOptions)');

  return lines.join('\n    ');
}

/**
 * Generate mParticle initialization code for Objective-C AppDelegate. Exported for tests.
 */
export function generateObjcInitCode(props: MParticlePluginProps): string {
  const {
    iosApiKey,
    iosApiSecret,
    logLevel,
    environment,
    useEmptyIdentifyRequest = true,
    dataPlanId,
    dataPlanVersion,
  } = props;

  const lines: string[] = [
    '// mParticle SDK initialization',
    `MParticleOptions *mParticleOptions = [MParticleOptions optionsWithKey:@"${iosApiKey}"`,
    `                                                               secret:@"${iosApiSecret}"];`,
  ];

  const objcLogLevel = getObjcLogLevel(logLevel);
  if (objcLogLevel) {
    lines.push(`mParticleOptions.logLevel = ${objcLogLevel};`);
  }

  const objcEnvironment = getObjcEnvironment(environment);
  if (objcEnvironment) {
    lines.push(`mParticleOptions.environment = ${objcEnvironment};`);
  }

  if (dataPlanId) {
    lines.push(`mParticleOptions.dataPlanId = @"${dataPlanId}";`);
    if (dataPlanVersion) {
      lines.push(`mParticleOptions.dataPlanVersion = @(${dataPlanVersion});`);
    }
  }

  if (useEmptyIdentifyRequest) {
    lines.push(
      'MPIdentityApiRequest *identifyRequest = [MPIdentityApiRequest requestWithEmptyUser];'
    );
    lines.push('mParticleOptions.identifyRequest = identifyRequest;');
  }

  const customBaseUrl = getCustomBaseUrl(props);
  const pinningDisabled = props.pinningDisabled === true;
  const certificates = getIosCertificates(props);
  if (customBaseUrl || pinningDisabled || certificates.length > 0) {
    lines.push(
      'MPNetworkOptions *networkOptions = [[MPNetworkOptions alloc] init];'
    );
    if (customBaseUrl) {
      lines.push(
        `networkOptions.customBaseURL = [NSURL URLWithString:@${JSON.stringify(
          customBaseUrl
        )}];`
      );
    }
    if (pinningDisabled) {
      lines.push('networkOptions.pinningDisabledInDevelopment = YES;');
    }
    if (certificates.length > 0) {
      lines.push(
        `networkOptions.certificates = @[${certificates
          .map(
            certificate =>
              `[[NSData alloc] initWithBase64EncodedString:@"${certificate}" options:0]`
          )
          .join(', ')}];`
      );
    }
    lines.push('mParticleOptions.networkOptions = networkOptions;');
  }

  lines.push('[[MParticle sharedInstance] startWithOptions:mParticleOptions];');

  return lines.join('\n  ');
}

/**
 * Add mParticle configuration to AppDelegate
 * Handles both Swift and Objective-C/Objective-C++
 */
export function applyMParticleAppDelegate(
  contents: string,
  language: string,
  props: MParticlePluginProps
): string {
  const initializedByHand =
    !contents.includes(`@generated begin ${MPARTICLE_TAG}-init `) &&
    (contents.includes('MParticleOptions') ||
      contents.includes('mParticleOptions'));
  if (initializedByHand) {
    return contents;
  }

  if (language === 'swift') {
    return addMParticleToSwiftAppDelegate(contents, props);
  }
  if (language === 'objc' || language === 'objcpp') {
    return addMParticleToObjcAppDelegate(contents, props);
  }
  console.warn(
    `[react-native-mparticle] Unsupported AppDelegate language: ${language}. ` +
      'mParticle initialization must be added manually.'
  );
  return contents;
}

const withMParticleAppDelegate: ConfigPlugin<MParticlePluginProps> = (
  config,
  props
) => {
  return withAppDelegate(config, config => {
    const { contents, language } = config.modResults;
    config.modResults.contents = applyMParticleAppDelegate(
      contents,
      language,
      props
    );
    return config;
  });
};

/**
 * Add mParticle import and initialization to Swift AppDelegate
 */
function addMParticleToSwiftAppDelegate(
  contents: string,
  props: MParticlePluginProps
): string {
  // Add import statement
  // Use mergeContents for safe, idempotent code injection
  const withImport = mergeContents({
    src: contents,
    newSrc: 'import mParticle_Apple_SDK',
    anchor: /import Expo/,
    offset: 1, // Add after the anchor
    tag: `${MPARTICLE_TAG}-import`,
    comment: '//',
  });

  // Generate initialization code
  const initCode = generateSwiftInitCode(props);

  // Find the right place to add initialization code
  // For Expo SDK 53+, it should be in didFinishLaunchingWithOptions before the return
  // Look for the return super.application pattern
  const withInit = mergeContents({
    src: withImport.contents,
    newSrc: `\n    ${initCode}\n`,
    anchor:
      /return super\.application\(application, didFinishLaunchingWithOptions: launchOptions\)/,
    offset: 0, // Add before the anchor
    tag: `${MPARTICLE_TAG}-init`,
    comment: '//',
  });

  return withInit.contents;
}

/**
 * Add mParticle import and initialization to Objective-C AppDelegate
 */
function addMParticleToObjcAppDelegate(
  contents: string,
  props: MParticlePluginProps
): string {
  // Add import statement after React import or first import
  const withImport = mergeContents({
    src: contents,
    newSrc: '#import "mParticle.h"',
    anchor: /#import <React\/RCTBundleURLProvider\.h>|#import "AppDelegate\.h"/,
    offset: 1, // Add after the anchor
    tag: `${MPARTICLE_TAG}-import`,
    comment: '//',
  });

  // Generate initialization code
  const initCode = generateObjcInitCode(props);

  // Try different patterns for where to insert the init code
  let result = withImport.contents;

  // Pattern 1: Expo's return [super application...
  if (
    result.includes(
      'return [super application:application didFinishLaunchingWithOptions:launchOptions];'
    )
  ) {
    const withInit = mergeContents({
      src: result,
      newSrc: `\n  ${initCode}\n`,
      anchor:
        /return \[super application:application didFinishLaunchingWithOptions:launchOptions\];/,
      offset: 0,
      tag: `${MPARTICLE_TAG}-init`,
      comment: '//',
    });
    result = withInit.contents;
  }
  // Pattern 2: self.initialProps = @{};
  else if (result.includes('self.initialProps = @{};')) {
    const withInit = mergeContents({
      src: result,
      newSrc: `\n  ${initCode}\n`,
      anchor: /self\.initialProps = @\{\};/,
      offset: 1,
      tag: `${MPARTICLE_TAG}-init`,
      comment: '//',
    });
    result = withInit.contents;
  }
  // Pattern 3: return YES;
  else if (result.includes('return YES;')) {
    const withInit = mergeContents({
      src: result,
      newSrc: `\n  ${initCode}\n`,
      anchor: /return YES;/,
      offset: 0,
      tag: `${MPARTICLE_TAG}-init`,
      comment: '//',
    });
    result = withInit.contents;
  }

  return result;
}

/**
 * Known transitive dependencies that need dynamic linking for each kit
 * These are dependencies of mParticle kits that must also be dynamic frameworks
 */
const KIT_TRANSITIVE_DEPENDENCIES: Record<string, string[]> = {
  'mParticle-Rokt': [
    'Rokt-Widget',
    'RoktContracts',
    'RoktUXHelper',
    'DcuiSchema',
  ],
  // Add other kit dependencies here as needed
  // "mParticle-Amplitude": [],
  // "mParticle-Braze": [],
};

const KIT_VERSION_REQUIREMENTS: Record<string, string> = {
  // CocoaPods trunk is read-only: 9.7.6 is the newest mParticle-Rokt published there.
  'mParticle-Rokt': "'>= 9.7.6', '< 10.0'",
};

/**
 * Get all pods that need dynamic framework linking
 */
function getDynamicFrameworkPods(iosKits?: string[]): string[] {
  const pods = [
    'mParticle-Apple-SDK',
    'mParticle-Apple-SDK-ObjC',
    'mParticle-Apple-SDK-Swift',
  ];

  if (iosKits) {
    for (const kit of iosKits) {
      pods.push(kit);
      // Add transitive dependencies for this kit
      const transitiveDeps = KIT_TRANSITIVE_DEPENDENCIES[kit];
      if (transitiveDeps) {
        pods.push(...transitiveDeps);
      }
    }
  }

  return [...new Set(pods)]; // Remove duplicates
}

function getKitPodDeclaration(kit: string): string {
  const versionRequirement = KIT_VERSION_REQUIREMENTS[kit];
  return versionRequirement
    ? `  pod '${kit}', ${versionRequirement}`
    : `  pod '${kit}'`;
}

/**
 * The kits Swift Package Manager mode knows by CocoaPods name. The pod's Podfile helper reads the same
 * file, so the two cannot disagree.
 */
interface SpmKitTable {
  kits: Record<string, { url: string; product: string }>;
  swiftPackageOnly: string[];
}

function readSpmKitTable(): SpmKitTable {
  // plugin/src or plugin/build → the package root.
  const file = path.join(
    __dirname,
    '..',
    '..',
    'ios',
    'mparticle_spm_kits.json'
  );
  return JSON.parse(fs.readFileSync(file, 'utf-8'));
}

const SPM_START =
  '# mParticle Swift Package Manager settings (added by react-native-mparticle expo plugin)';
const SPM_END = '# end of mParticle Swift Package Manager settings';

// These values are written into the Podfile as Ruby string literals, so allow no quotes or escapes.
const SPM_URL = /^https:\/\/[A-Za-z0-9._~/-]+$/;
const SPM_NAME = /^[A-Za-z0-9._+-]+$/;

function rubyString(value: string, pattern: RegExp, what: string): string {
  if (!pattern.test(value)) {
    throw new Error(
      `react-native-mparticle plugin: invalid ${what} ${JSON.stringify(value)}`
    );
  }
  return `'${value}'`;
}

function getSpmSettings(props: MParticlePluginProps): string[] {
  const table = readSpmKitTable();
  const names = (props.iosKits ?? []).map(kit => {
    if (!table.kits[kit]) {
      throw new Error(
        `react-native-mparticle plugin: iosKits entry "${kit}" has no known Swift package. ` +
          'List it in iosSpmKits as { url, product, version }, or set iosDependencyManager to "cocoapods".'
      );
    }
    return rubyString(kit, SPM_NAME, 'iosKits entry');
  });
  const custom = (props.iosSpmKits ?? []).map(kit => {
    const fields = [
      `url: ${rubyString(kit.url, SPM_URL, 'Swift package URL')}`,
      `product: ${rubyString(kit.product, SPM_NAME, 'Swift package product')}`,
    ];
    if (kit.version) {
      fields.push(
        `version: ${rubyString(kit.version, SPM_NAME, 'Swift package version')}`
      );
    }
    return `{ ${fields.join(', ')} }`;
  });
  const lines = [`$RNMParticleSPMKits = [${[...names, ...custom].join(', ')}]`];
  if (props.iosSdkVersion) {
    lines.push(
      `$RNMParticleSPMCoreVersion = ${rubyString(
        props.iosSdkVersion,
        SPM_NAME,
        'iosSdkVersion'
      )}`
    );
  }
  return lines;
}

/**
 * Writes this plugin's Podfile settings above the first target block, which evaluates the podspec.
 * A second prebuild replaces them, so changed versions or kits are picked up.
 */
function setSpmSettings(podfileContent: string, lines: string[]): string {
  const block = [SPM_START, ...lines, SPM_END, ''].join('\n');
  const existing = new RegExp(
    `${escapeRegExp(SPM_START)}\\n[\\s\\S]*?${escapeRegExp(SPM_END)}\\n`
  );
  if (existing.test(podfileContent)) {
    return podfileContent.replace(existing, () => block);
  }
  const firstTarget = /^target /m;
  if (!firstTarget.test(podfileContent)) {
    throw new Error(
      'react-native-mparticle plugin: no target block found in ios/Podfile'
    );
  }
  return podfileContent.replace(firstTarget, match => `${block}\n${match}`);
}

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/**
 * Returns the Podfile with this plugin's changes applied. Exported for tests.
 */
export function applyMParticlePodfileMods(
  podfileContent: string,
  props: MParticlePluginProps
): string {
  const manager = props.iosDependencyManager ?? 'spm';
  if (manager === 'spm') {
    // The pod's Podfile helper links the core SDK and these kits; no pods or pre_install hook.
    return setSpmSettings(podfileContent, getSpmSettings(props));
  }
  if (manager !== 'cocoapods') {
    throw new Error(
      `react-native-mparticle plugin: iosDependencyManager must be "spm" or "cocoapods", got ${JSON.stringify(
        manager
      )}`
    );
  }

  const { swiftPackageOnly: spmOnlyKits } = readSpmKitTable();
  const swiftPackageOnly = (props.iosKits ?? []).filter(kit =>
    spmOnlyKits.includes(kit)
  );
  if (swiftPackageOnly.length > 0) {
    throw new Error(
      `react-native-mparticle plugin: ${swiftPackageOnly.join(
        ', '
      )} is supported only from Swift Package Manager, ` +
        'so it needs iosDependencyManager "spm".'
    );
  }
  podfileContent = setSpmSettings(podfileContent, [
    '$RNMParticleDisableSPM = true',
  ]);

  // Add pre_install hook for dynamic framework linking if not already present
  if (!podfileContent.includes('mParticle-Apple-SDK')) {
    // Get all pods that need dynamic linking (including transitive dependencies)
    const dynamicPods = getDynamicFrameworkPods(props.iosKits);
    const podConditions = dynamicPods
      .map(pod => `pod.name == '${pod}'`)
      .join(' || ');

    const preInstallHook = `
# mParticle dynamic framework linking (added by react-native-mparticle expo plugin)
pre_install do |installer|
  installer.pod_targets.each do |pod|
    if ${podConditions}
      def pod.build_type;
        Pod::BuildType.new(:linkage => :dynamic, :packaging => :framework)
      end
    end
  end
end
`;

    // Add pre_install hook after platform declaration
    const platformRegex = /platform :ios.*\n/;
    if (platformRegex.test(podfileContent)) {
      podfileContent = podfileContent.replace(
        platformRegex,
        `$&${preInstallHook}`
      );
    }
  }

  // Add kit pods if specified. Kits are matched individually so a Podfile that
  // already declares one kit does not get it re-injected alongside a missing one.
  if (props.iosKits && props.iosKits.length > 0) {
    const missingKits = props.iosKits.filter(
      kit => !podfileContent.includes(`pod '${kit}'`)
    );

    if (missingKits.length > 0) {
      const kitPods = missingKits.map(getKitPodDeclaration).join('\n');

      // Add kit pods inside the main target block
      // Look for use_react_native! and add after it
      const useReactNativeRegex = /(use_react_native!\([^)]*\))/s;
      if (useReactNativeRegex.test(podfileContent)) {
        podfileContent = podfileContent.replace(
          useReactNativeRegex,
          `$1\n\n  # mParticle kits (added by react-native-mparticle expo plugin)\n${kitPods}`
        );
      }
    }
  }

  return podfileContent;
}

/**
 * Add kit pods and pre_install hook to Podfile, or the Swift Package Manager mode lines
 */
const withMParticlePodfile: ConfigPlugin<MParticlePluginProps> = (
  config,
  props
) => {
  return withDangerousMod(config, [
    'ios',
    async config => {
      const podfilePath = path.join(
        config.modRequest.platformProjectRoot,
        'Podfile'
      );

      if (!fs.existsSync(podfilePath)) {
        return config;
      }

      const podfileContent = fs.readFileSync(podfilePath, 'utf-8');
      fs.writeFileSync(
        podfilePath,
        applyMParticlePodfileMods(podfileContent, props)
      );

      return config;
    },
  ]);
};

/**
 * Apply all iOS-specific mParticle configurations
 */
export const withMParticleIOS: ConfigPlugin<MParticlePluginProps> = (
  config,
  props
) => {
  config = withMParticleAppDelegate(config, props);
  config = withMParticlePodfile(config, props);

  return config;
};
