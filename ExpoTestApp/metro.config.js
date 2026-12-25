const { getDefaultConfig } = require('expo/metro-config');
const path = require('path');

const config = getDefaultConfig(__dirname);
const appNodeModules = path.resolve(__dirname, 'node_modules');
const defaultResolveRequest = config.resolver.resolveRequest;

// Add the parent directory (react-native-mparticle) to watch folders
config.watchFolders = [path.resolve(__dirname, '..')];

// Make sure Metro can resolve the local package
config.resolver.nodeModulesPaths = [
  appNodeModules,
  path.resolve(__dirname, '..', 'node_modules'),
];

// Pin react to the app's copy so the linked package's React 18 devDependency
// is never bundled alongside the app's React 19.
config.resolver.resolveRequest = (context, moduleName, platform) => {
  const resolve = defaultResolveRequest || context.resolveRequest;
  if (moduleName === 'react' || moduleName.startsWith('react/')) {
    return resolve(
      {
        ...context,
        nodeModulesPaths: [appNodeModules],
        disableHierarchicalLookup: true,
      },
      moduleName,
      platform
    );
  }
  return resolve(context, moduleName, platform);
};

module.exports = config;
