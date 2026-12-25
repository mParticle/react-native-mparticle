# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Add `createReactNavigationScreenTrackingHandlers` for React Navigation automatic screen tracking, using per-instance `route.key` values, live route-key reads for mount-effect placements, and owner-scoped unmount cleanup
- Add `useExpoRouterScreenTracking` for Expo Router automatic screen tracking, deriving screen names from `useSegments()` and reading per-instance `route.key` values via `navigationRef`
- Bridge `reportWrapperRoute` for manual route reporting from custom or unsupported routers

### Changed

- Require `android-core` and `android-rokt-kit` `6.3.0+` on Android and `mParticle-Apple-SDK` `9.11.0+` via Swift Package Manager on iOS for automatic screen tracking (CocoaPods `9.7.6` remains a no-op)

### Fixed

- Report this SDK's version to mParticle on Android instead of an empty string, so kits receive it

## [4.0.3] - 2026-12-16

### Fixed

- Require mParticle Apple SDK 9.9.0 and Android SDK 6.2.0

### Changed

- Bump the security group across 2 directories with 1 update
- Bump org.jlleitschuh.gradle.ktlint from 14.2.0 to 15.0.0 in /android in the major group across 1 directory

## [4.0.2] - 2026-12-16

### Fixed

- Report the wrapper SDK version on Android
- Report the package version as the iOS wrapper SDK version

### Changed

- Bump the minor-and-patch group across 2 directories with 9 updates
- Remove agent instruction files

## [4.0.1] - 2026-12-11

### Fixed

- Make iOS pinningDisabled development-only and add iosCertificates in the Expo plugin
- Inherit compileSdkVersion from host app
- Stop iOS getUserIdentities crashing on the New Architecture

### Changed

- Stabilize Android build checks ([#471](https://github.com/mParticle/react-native-mparticle/pull/471))
- Bump zizmorcore/zizmor-action from 0.7.1 to 0.8.1 ([#466](https://github.com/mParticle/react-native-mparticle/pull/466))
- Bump qs from 6.16.0 to 6.16.2 in /sample ([#472](https://github.com/mParticle/react-native-mparticle/pull/472))
- Bump com.mparticle:android-rokt-kit from 6.1.9 to 6.1.10 in /android ([#469](https://github.com/mParticle/react-native-mparticle/pull/469))
- Bump brace-expansion from 1.1.11 to 1.1.22 ([#473](https://github.com/mParticle/react-native-mparticle/pull/473))
- Run the release draft in a release environment ([#470](https://github.com/mParticle/react-native-mparticle/pull/470))
- Run the npm publish in the release environment
- Remove unused expo-status-bar from the Expo test app
- Update vulnerable dev dependencies in the yarn lockfiles
- Update xcodeproj requirement from < 1.26.0 to < 1.29.0 in /sample
- Bump org.mockito:mockito-core in /android
- Bump ts-jest
- Bump org.mockito:mockito-android in /android
- Bump androidx.annotation:annotation in /android
- Update the minimatch resolution to 11.0.10 in react-native-mparticle
- Install the sample app from its committed yarn.lock
- Bump org.jetbrains.kotlin:kotlin-gradle-plugin in /android
- Bump com.mparticle:android-core in /android
- Bump @react-native/eslint-config in /sample
- Bump the minor-and-patch group in /.github/workflows with 3 updates
- Bump net.bytebuddy:byte-buddy-agent in /android
- Bump com.mparticle:android-rokt-kit in /android
- Remove Dependabot config from the private-source public mirrors
- Bump org.sonarqube in /android
- Bump actions/setup-node from 7.1.0 to 7.2.0 in /.github/workflows in the minor-and-patch group across 1 directory
- Fix 6 Dependabot alerts in react-native-mparticle dev tooling and sample
- Add version bump script

## [4.0.0] - 2026-10-26

### Breaking Changes

- Swift Package Manager by default on iOS; placeholder names only in selectPlacements ([#436](https://github.com/mParticle/react-native-mparticle/pull/436))

### Fixed

- Default the Swift Package Manager core SDK to 9.7.4 ([#458](https://github.com/mParticle/react-native-mparticle/pull/458))
- Unlink kits dropped from $RNMParticleSPMKits ([#455](https://github.com/mParticle/react-native-mparticle/pull/455))
- Remove adbOptions block that breaks builds on AGP 9 ([#430](https://github.com/mParticle/react-native-mparticle/pull/430))

### Changed

- Bump trunk-io/trunk-action from 1.3.1 to 2.0.0 ([#457](https://github.com/mParticle/react-native-mparticle/pull/457))
- Enforce workflow security checks ([#456](https://github.com/mParticle/react-native-mparticle/pull/456))
- Bump launch-editor from 2.14.1 to 2.14.2 in /sample ([#454](https://github.com/mParticle/react-native-mparticle/pull/454))
- Bump shell-quote from 1.10.0 to 1.12.0 in /sample ([#444](https://github.com/mParticle/react-native-mparticle/pull/444))
- Bump futureware-tech/simulator-action from 5 to 6 ([#442](https://github.com/mParticle/react-native-mparticle/pull/442))
- Bump com.mparticle:android-core from 6.1.5 to 6.1.9 in /android ([#450](https://github.com/mParticle/react-native-mparticle/pull/450))
- Bump actions/create-github-app-token from 3.2.0 to 3.3.0 ([#449](https://github.com/mParticle/react-native-mparticle/pull/449))
- Bump zizmorcore/zizmor-action from 0.6.4 to 0.7.1 ([#448](https://github.com/mParticle/react-native-mparticle/pull/448))
- Bump actions/setup-node from 7.0.0 to 7.1.0 ([#443](https://github.com/mParticle/react-native-mparticle/pull/443))
- Bump handlebars from 4.7.9 to 4.7.10 ([#447](https://github.com/mParticle/react-native-mparticle/pull/447))
- Remove the failing issue auto-close workflow ([#437](https://github.com/mParticle/react-native-mparticle/pull/437))
- Add agent instructions with public repository confidentiality rules ([#435](https://github.com/mParticle/react-native-mparticle/pull/435))
- Bump com.mparticle:android-rokt-kit from 6.1.4 to 6.1.5 in /android ([#433](https://github.com/mParticle/react-native-mparticle/pull/433))
- Bump com.mparticle:android-rokt-kit from 6.1.3 to 6.1.4 in /android ([#431](https://github.com/mParticle/react-native-mparticle/pull/431))
- Support releases from maintenance branches ([#420](https://github.com/mParticle/react-native-mparticle/pull/420))

## [3.4.0] - 2026-09-28

### Added

- Resolve embedded placeholders by placeholderName ([#410](https://github.com/mParticle/react-native-mparticle/pull/410))

### Fixed

- Default roktConfig so iOS no longer crashes when it is omitted ([#418](https://github.com/mParticle/react-native-mparticle/pull/418))

### Changed

- Bump org.mockito:mockito-android from 5.23.0 to 5.24.0 in /android ([#413](https://github.com/mParticle/react-native-mparticle/pull/413))
- Bump com.mparticle:android-core from 6.1.2 to 6.1.3 in /android ([#411](https://github.com/mParticle/react-native-mparticle/pull/411))

## [3.3.6] - 2026-09-24

### Fixed

- Keep embedded Rokt view at SDK-reported height on New Architecture ([#408](https://github.com/mParticle/react-native-mparticle/pull/408))

### Changed

- Bump zizmorcore/zizmor-action from 0.6.3 to 0.6.4 ([#405](https://github.com/mParticle/react-native-mparticle/pull/405))
- Bump com.mparticle:android-core from 6.0.4 to 6.1.2 in /android ([#406](https://github.com/mParticle/react-native-mparticle/pull/406))
- Add zizmor security scan ([#402](https://github.com/mParticle/react-native-mparticle/pull/402))

## [3.3.5] - 2026-09-18

### Fixed

- Restore legacy-architecture build and collapse duplicate RCTConvert categories ([#396](https://github.com/mParticle/react-native-mparticle/pull/396))
- Attribute Handling of non-strings and colorMode for roktConfig ([#354](https://github.com/mParticle/react-native-mparticle/pull/354))
- Register RoktEventManager as a TurboModule so events survive bridgeless ([#376](https://github.com/mParticle/react-native-mparticle/pull/376))

### Changed

- Restore secure tokenless npm publishing ([#400](https://github.com/mParticle/react-native-mparticle/pull/400))
- Release 3.3.4 ([#399](https://github.com/mParticle/react-native-mparticle/pull/399))
- Remove repo-level PR template ([#395](https://github.com/mParticle/react-native-mparticle/pull/395))
- Bump org.sonarqube from 7.4.0.8496 to 7.5.0.8588 in /android ([#389](https://github.com/mParticle/react-native-mparticle/pull/389))
- Bump com.mparticle:android-core from 6.0.2 to 6.0.4 in /android ([#391](https://github.com/mParticle/react-native-mparticle/pull/391))
- Bump com.mparticle:android-rokt-kit from 6.0.2 to 6.0.4 in /android ([#392](https://github.com/mParticle/react-native-mparticle/pull/392))
- Bump joi from 17.13.3 to 17.13.7 in /sample ([#386](https://github.com/mParticle/react-native-mparticle/pull/386))
- Bump org.mockito:mockito-android from 5.8.0 to 5.23.0 in /android ([#317](https://github.com/mParticle/react-native-mparticle/pull/317))
- Bump js-yaml from 4.1.0 to 4.1.1 ([#267](https://github.com/mParticle/react-native-mparticle/pull/267))
- Bump baseline-browser-mapping from 2.9.19 to 2.11.21 ([#385](https://github.com/mParticle/react-native-mparticle/pull/385))
- Bump launch-editor from 2.13.1 to 2.14.1 in /sample ([#340](https://github.com/mParticle/react-native-mparticle/pull/340))
- Bump org.jlleitschuh.gradle.ktlint from 13.0.0 to 14.2.0 in /android ([#320](https://github.com/mParticle/react-native-mparticle/pull/320))
- Bump androidx.annotation:annotation from 1.7.1 to 1.9.1 in /android ([#235](https://github.com/mParticle/react-native-mparticle/pull/235))
- Bump flatted from 3.3.3 to 3.4.2 ([#297](https://github.com/mParticle/react-native-mparticle/pull/297))
- Bump flatted from 3.3.4 to 3.4.2 in /sample ([#298](https://github.com/mParticle/react-native-mparticle/pull/298))
- Bump picomatch from 2.3.1 to 2.3.2 ([#300](https://github.com/mParticle/react-native-mparticle/pull/300))
- Bump yaml from 2.8.2 to 2.8.3 in /sample ([#301](https://github.com/mParticle/react-native-mparticle/pull/301))
- Bump fast-xml-parser from 4.5.4 to 4.5.6 in /sample ([#303](https://github.com/mParticle/react-native-mparticle/pull/303))
- Bump lodash from 4.17.23 to 4.18.1 in /sample ([#304](https://github.com/mParticle/react-native-mparticle/pull/304))
- Bump lodash from 4.17.23 to 4.18.1 ([#305](https://github.com/mParticle/react-native-mparticle/pull/305))
- Bump @babel/plugin-transform-modules-systemjs from 7.29.0 to 7.29.4 ([#322](https://github.com/mParticle/react-native-mparticle/pull/322))
- Bump @babel/plugin-transform-modules-systemjs from 7.29.0 to 7.29.4 in /sample ([#326](https://github.com/mParticle/react-native-mparticle/pull/326))
- Bump form-data from 4.0.5 to 4.0.6 ([#342](https://github.com/mParticle/react-native-mparticle/pull/342))
- Bump @babel/core from 7.29.0 to 7.29.6 in /sample ([#346](https://github.com/mParticle/react-native-mparticle/pull/346))
- Bump ws from 8.19.0 to 8.21.1 ([#360](https://github.com/mParticle/react-native-mparticle/pull/360))
- Bump shell-quote from 1.8.3 to 1.10.0 in /sample ([#361](https://github.com/mParticle/react-native-mparticle/pull/361))
- Bump org.sonarqube from 4.4.1.3373 to 7.4.0.8496 in /android ([#371](https://github.com/mParticle/react-native-mparticle/pull/371))
- Bump com.mparticle:android-core from 6.0.1 to 6.0.2 in /android ([#374](https://github.com/mParticle/react-native-mparticle/pull/374))
- Bump browserslist from 4.28.1 to 4.28.8 in /sample ([#382](https://github.com/mParticle/react-native-mparticle/pull/382))
- Correct Fabric dependency provider requirement to React Native 0.77 ([#383](https://github.com/mParticle/react-native-mparticle/pull/383))
- Bump actions/setup-node from 6 to 7 ([#356](https://github.com/mParticle/react-native-mparticle/pull/356))
- Bump actions/checkout from 6 to 7 ([#343](https://github.com/mParticle/react-native-mparticle/pull/343))
- Correct README iOS setup and JS API for 3.x ([#381](https://github.com/mParticle/react-native-mparticle/pull/381))
- Add 2.x to 3.x migration guide ([#380](https://github.com/mParticle/react-native-mparticle/pull/380))

## [3.3.4] - 2026-09-18

### Fixed

- Restore legacy-architecture build and collapse duplicate RCTConvert categories ([#396](https://github.com/mParticle/react-native-mparticle/pull/396))
- Attribute Handling of non-strings and colorMode for roktConfig ([#354](https://github.com/mParticle/react-native-mparticle/pull/354))
- Register RoktEventManager as a TurboModule so events survive bridgeless ([#376](https://github.com/mParticle/react-native-mparticle/pull/376))

### Changed

- Remove repo-level PR template ([#395](https://github.com/mParticle/react-native-mparticle/pull/395))
- Bump org.sonarqube from 7.4.0.8496 to 7.5.0.8588 in /android ([#389](https://github.com/mParticle/react-native-mparticle/pull/389))
- Bump com.mparticle:android-core from 6.0.2 to 6.0.4 in /android ([#391](https://github.com/mParticle/react-native-mparticle/pull/391))
- Bump com.mparticle:android-rokt-kit from 6.0.2 to 6.0.4 in /android ([#392](https://github.com/mParticle/react-native-mparticle/pull/392))
- Bump joi from 17.13.3 to 17.13.7 in /sample ([#386](https://github.com/mParticle/react-native-mparticle/pull/386))
- Bump org.mockito:mockito-android from 5.8.0 to 5.23.0 in /android ([#317](https://github.com/mParticle/react-native-mparticle/pull/317))
- Bump js-yaml from 4.1.0 to 4.1.1 ([#267](https://github.com/mParticle/react-native-mparticle/pull/267))
- Bump baseline-browser-mapping from 2.9.19 to 2.11.21 ([#385](https://github.com/mParticle/react-native-mparticle/pull/385))
- Bump launch-editor from 2.13.1 to 2.14.1 in /sample ([#340](https://github.com/mParticle/react-native-mparticle/pull/340))
- Bump org.jlleitschuh.gradle.ktlint from 13.0.0 to 14.2.0 in /android ([#320](https://github.com/mParticle/react-native-mparticle/pull/320))
- Bump androidx.annotation:annotation from 1.7.1 to 1.9.1 in /android ([#235](https://github.com/mParticle/react-native-mparticle/pull/235))
- Bump flatted from 3.3.3 to 3.4.2 ([#297](https://github.com/mParticle/react-native-mparticle/pull/297))
- Bump flatted from 3.3.4 to 3.4.2 in /sample ([#298](https://github.com/mParticle/react-native-mparticle/pull/298))
- Bump picomatch from 2.3.1 to 2.3.2 ([#300](https://github.com/mParticle/react-native-mparticle/pull/300))
- Bump yaml from 2.8.2 to 2.8.3 in /sample ([#301](https://github.com/mParticle/react-native-mparticle/pull/301))
- Bump fast-xml-parser from 4.5.4 to 4.5.6 in /sample ([#303](https://github.com/mParticle/react-native-mparticle/pull/303))
- Bump lodash from 4.17.23 to 4.18.1 in /sample ([#304](https://github.com/mParticle/react-native-mparticle/pull/304))
- Bump lodash from 4.17.23 to 4.18.1 ([#305](https://github.com/mParticle/react-native-mparticle/pull/305))
- Bump @babel/plugin-transform-modules-systemjs from 7.29.0 to 7.29.4 ([#322](https://github.com/mParticle/react-native-mparticle/pull/322))
- Bump @babel/plugin-transform-modules-systemjs from 7.29.0 to 7.29.4 in /sample ([#326](https://github.com/mParticle/react-native-mparticle/pull/326))
- Bump form-data from 4.0.5 to 4.0.6 ([#342](https://github.com/mParticle/react-native-mparticle/pull/342))
- Bump @babel/core from 7.29.0 to 7.29.6 in /sample ([#346](https://github.com/mParticle/react-native-mparticle/pull/346))
- Bump ws from 8.19.0 to 8.21.1 ([#360](https://github.com/mParticle/react-native-mparticle/pull/360))
- Bump shell-quote from 1.8.3 to 1.10.0 in /sample ([#361](https://github.com/mParticle/react-native-mparticle/pull/361))
- Bump org.sonarqube from 4.4.1.3373 to 7.4.0.8496 in /android ([#371](https://github.com/mParticle/react-native-mparticle/pull/371))
- Bump com.mparticle:android-core from 6.0.1 to 6.0.2 in /android ([#374](https://github.com/mParticle/react-native-mparticle/pull/374))
- Bump browserslist from 4.28.1 to 4.28.8 in /sample ([#382](https://github.com/mParticle/react-native-mparticle/pull/382))
- Correct Fabric dependency provider requirement to React Native 0.77 ([#383](https://github.com/mParticle/react-native-mparticle/pull/383))
- Bump actions/setup-node from 6 to 7 ([#356](https://github.com/mParticle/react-native-mparticle/pull/356))
- Bump actions/checkout from 6 to 7 ([#343](https://github.com/mParticle/react-native-mparticle/pull/343))
- Correct README iOS setup and JS API for 3.x ([#381](https://github.com/mParticle/react-native-mparticle/pull/381))
- Add 2.x to 3.x migration guide ([#380](https://github.com/mParticle/react-native-mparticle/pull/380))

## [3.3.3] - 2026-08-25

### Fixed

- Map All Commerce Fields on iOS New Architecture ([#378](https://github.com/mParticle/react-native-mparticle/pull/378))
- Resolve Rokt placeholders via RCTViewRegistry ([#377](https://github.com/mParticle/react-native-mparticle/pull/377))
- Forward impression events instead of null events ([#375](https://github.com/mParticle/react-native-mparticle/pull/375))

### Changed

- Bump com.mparticle:android-rokt-kit from 6.0.0 to 6.0.1 in /android ([#373](https://github.com/mParticle/react-native-mparticle/pull/373))

## [3.3.2] - 2026-07-29

### Fixed

- Prevent Rokt layout views from collapsing to zero height ([#368](https://github.com/mParticle/react-native-mparticle/pull/368))
- Report React Native wrapper type on every selectPlacements call ([#357](https://github.com/mParticle/react-native-mparticle/pull/357))
- Log commerce events without transaction attributes ([#367](https://github.com/mParticle/react-native-mparticle/pull/367))

### Changed

- Raise Rokt iOS floor to 5.3 via mParticle-Rokt 9.3.1 ([#369](https://github.com/mParticle/react-native-mparticle/pull/369))

## [3.3.1] - 2026-07-24

### Fixed

- Preserve null custom attributes and iOS New Arch product attributes ([#362](https://github.com/mParticle/react-native-mparticle/pull/362))

## [3.3.0] - 2026-07-24

### Added

- Support mParticle Android SDK 6 ([#358](https://github.com/mParticle/react-native-mparticle/pull/358))

## [3.2.0] - 2026-06-25

### Added

- Expose device-based consent APIs in React Native bridge ([#351](https://github.com/mParticle/react-native-mparticle/pull/351))

## [3.1.5] - 2026-06-22

### Changed

- Bump mParticle core/rokt-kit floor to 5.79.2 (carries roktsdk 4.14.5 deferred-init fix) ([#344](https://github.com/mParticle/react-native-mparticle/pull/344))
- Add opt-in deferred-init edge-case example (Android) ([#341](https://github.com/mParticle/react-native-mparticle/pull/341))
- Add iOS Integration Style Unit Tests ([#338](https://github.com/mParticle/react-native-mparticle/pull/338))

## [3.1.4] - 2026-06-05

### Added

- Java enum for MPCommerceEventActionType was base 1 ([#336](https://github.com/mParticle/react-native-mparticle/pull/336))

## [3.1.3] - 2026-06-02

### Added

- Add pinningDisabled option in Expo ([#334](https://github.com/mParticle/react-native-mparticle/pull/334))

## [3.1.2] - 2026-05-28

### Fixed

- Bound android kit upper version in expo config plugin ([#332](https://github.com/mParticle/react-native-mparticle/pull/332))

## [3.1.1] - 2026-05-27

### Fixed

- Pin android-core upper bound to prevent 6.0.0-rc.1 pull (#710) ([#329](https://github.com/mParticle/react-native-mparticle/pull/329))

### Changed

- Bump @tootallnate/once from 2.0.0 to 2.0.1 ([#328](https://github.com/mParticle/react-native-mparticle/pull/328))
- Bump actions/create-github-app-token from 3.1.1 to 3.2.0 ([#327](https://github.com/mParticle/react-native-mparticle/pull/327))

## [3.1.0] - 2026-05-14

### Added

- Support mParticle Apple SDK 9.2 ([#324](https://github.com/mParticle/react-native-mparticle/pull/324))

## [3.0.0] - 2026-04-16

### Added

- Support Shoppable ads and v9 of mParticle iOS SDK ([#311](https://github.com/mParticle/react-native-mparticle/pull/311))

For a full guide on Shoppable ads, see [Implementation guide: Shoppable Ads (`selectShoppableAds`) and iOS payment extensions](./ExpoTestApp/README.md#implementation-guide-shoppable-ads-selectshoppableads-and-ios-payment-extensions) in the Expo test app README.

### Changed

- Add --allow-same-version to draft release workflow ([#312](https://github.com/mParticle/react-native-mparticle/pull/312))

## [2.9.2] - 2026-04-15

### Fixed

- Remove SPM duplicate for mParticle-Apple-SDK ([#309](https://github.com/mParticle/react-native-mparticle/pull/309))

### Changed

- Bump peter-evans/create-pull-request from 8.1.0 to 8.1.1 ([#307](https://github.com/mParticle/react-native-mparticle/pull/307))
- Bump actions/create-github-app-token from 3.0.0 to 3.1.1 ([#306](https://github.com/mParticle/react-native-mparticle/pull/306))
- Bump maxim-lobanov/setup-xcode from 1.6.0 to 1.7.0 ([#299](https://github.com/mParticle/react-native-mparticle/pull/299))

## [2.9.1] - 2026-03-18

### Changed

- Add Additonal Diagnostic Logs ([#292](https://github.com/mParticle/react-native-mparticle/pull/292))
- Bump ffurrer2/extract-release-notes from 3.0.0 to 3.1.0 ([#295](https://github.com/mParticle/react-native-mparticle/pull/295))
- Bump actions/create-github-app-token from 2.2.1 to 3.0.0 ([#294](https://github.com/mParticle/react-native-mparticle/pull/294))
- Bump ncipollo/release-action from 1.20.0 to 1.21.0 ([#293](https://github.com/mParticle/react-native-mparticle/pull/293))
- Bump actions/checkout from 4 to 6 ([#290](https://github.com/mParticle/react-native-mparticle/pull/290))
- Bump actions/setup-node from 4 to 6 ([#291](https://github.com/mParticle/react-native-mparticle/pull/291))

## [2.9.0] - 2026-03-06

### Added

- Add SPM hybrid bridge for mParticle-Apple-SDK iOS dependency ([#283](https://github.com/mParticle/react-native-mparticle/pull/283))
- Add Expo config plugin for mParticle integration and create Expo test app ([#270](https://github.com/mParticle/react-native-mparticle/pull/270))

### Changed

- Release process ([#288](https://github.com/mParticle/react-native-mparticle/pull/288))
- Add trunk ([#285](https://github.com/mParticle/react-native-mparticle/pull/285))
- Bump fast-xml-parser from 4.5.3 to 4.5.4 in /sample ([#282](https://github.com/mParticle/react-native-mparticle/pull/282))
- Update sample app to ease testing ([#279](https://github.com/mParticle/react-native-mparticle/pull/279))
- Bump futureware-tech/simulator-action from 4 to 5 ([#281](https://github.com/mParticle/react-native-mparticle/pull/281))
- Update release workflow for npm OIDC authentication and bump up node version ([#273](https://github.com/mParticle/react-native-mparticle/pull/273))
- Update mParticle android sdk to version 5.76.1 in sample app ([#276](https://github.com/mParticle/react-native-mparticle/pull/276))
- Bump actions/checkout from 4 to 6 ([#268](https://github.com/mParticle/react-native-mparticle/pull/268))
- Bump actions/setup-node from 6.0.0 to 6.2.0 ([#274](https://github.com/mParticle/react-native-mparticle/pull/274))
- Bump actions/setup-node from 5.0.0 to 6.0.0 ([#263](https://github.com/mParticle/react-native-mparticle/pull/263))
- Bump actions/setup-node from 4.4.0 to 5.0.0 ([#258](https://github.com/mParticle/react-native-mparticle/pull/258))

### Fixed

- Log nil bridge before addUIBlock in New Architecture ([#287](https://github.com/mParticle/react-native-mparticle/pull/287))
- Prevent app crash in Release builds ([#286](https://github.com/mParticle/react-native-mparticle/pull/286))
- React Native Codegen issue with version 0.84 ([#284](https://github.com/mParticle/react-native-mparticle/pull/284))

## [2.8.1] - 2025-09-04

### Fixed

- Remove userIdentities key expectation in native iOS logic (#255)
- Use eventName in logEvent for Android (#254)

## [2.8.0] - 2025-08-07

### Changed

- Updated GitHub workflows for SDK release

## [2.7.13] - 2024-11-08

### Fixed

- Fix Swift File Support (#211)

## [2.7.12] - 2024-06-11

### Fixed

- Fix setVariant on Product (#207)

## [2.7.11] - 2024-04-03

### Fixed

- Add Static Library Install Steps (#204)

## [2.7.10] - 2024-03-12

### Added

- Add setLocation function (#196)

## [2.7.9] - 2023-12-07

### Added

- Add Media Event Type (#176)

## [2.7.8] - 2023-01-10

### Added

- Allow uploadInterval to be set manually (#95)
- Add Manual Upload (#86)

## [2.7.7] - 2022-10-19

### Fixed

- Correct quantity value conversion (#82)

## [2.7.6] - 2022-08-31

### Fixed

- Parse string values for transaction attributes to numbers (#81)

## [2.7.5] - 2022-07-28

### Fixed

- Update Android impression/promotion handling (#76)

## [2.7.4] - 2022-07-21

### Fixed

- Update podspec for tvOS support

## [2.7.3] - 2022-07-19

### Fixed

- Update podspec

## [2.7.2] - 2022-07-14

### Fixed

- Support tvOS implementation (#73)

## [2.7.1] - 2022-05-18

### Fixed

- Fix Android info() usages

## [2.7.0] - 2022-05-18

### Fixed

- Serialize Android getUserAttributes results to WritableMap

## [2.6.2] - 2022-03-31

### Added

- Add Android mapping for Commerce Events (currency, checkoutStep, checkoutOptions) (#63)
- Add upload bypass option for logScreen (#57)

## [2.6.1] - 2022-01-10

### Fixed

- Remove extra ProductActionType check (#59)
- Add custom attributes for ecommerce events (#58)

## [2.6.0] - 2021-09-22

### Fixed

- Remove deprecated jcenter references

## [2.5.0] - 2021-09-15

### Fixed

- Fix conditional around shouldUploadEvent (#51)
- Fix Boolean map customAttribute values crash on Android (#49)

## [2.4.13] - 2021-09-07

### Added

- Add shouldUploadEvent option for Android and iOS

## [2.4.12] - 2021-03-24

### Fixed

- Fix nullability issue for ATT timestamp

## [2.4.11] - 2021-03-23

### Changed

- Update UserIdentity enum

## [2.4.10] - 2021-03-17

### Added

- Add GetUserAttributes

## [2.4.9] - 2021-02-25

### Added

- Add ATT constants

## [2.4.8] - 2021-02-25

### Added

- ATT (App Tracking Transparency) support

## [2.4.7] - 2020-12-01

### Added

- Add error for invalid identities used in an identity request

## [2.4.6] - 2020-11-02

### Fixed

- Fix identity casting issue

## [2.4.5] - 2020-10-14

### Fixed

- Fix merge issue around getUserIdentities

## [2.4.4] - 2020-09-25

### Changed

- Update for iOS 14

## [2.4.3] - 2020-08-13

### Added

- Add CCPA support

## [2.4.2] - 2019-12-09

### Fixed

- Implement null check for session on iOS

## [2.4.1] - 2019-11-06

### Fixed

- Fix Android UserIdentities serialization

## [2.4.0] - 2019-10-21

### Added

- Add Consent State support for Android

## [2.3.3] - 2019-10-09

### Fixed

- Add null-check for Session object on Android

## [2.3.2] - 2019-09-26

### Fixed

- Add @ReactMethod decorator to getSession method

## [2.3.1] - 2019-08-27

### Added

- Implement getSession method

## [2.3.0] - 2019-07-09

### Added

- Implement Alias functionality

## [2.2.3] - 2019-06-18

### Fixed

- Use setUserAttributeList to set array values for iOS

## [2.2.2] - 2019-06-13

### Fixed

- Fix user identity conversion

## [2.2.1] - 2019-05-28

### Fixed

- Fix null User crash

## [2.2.0] - 2019-04-25

### Added

- Add Consent State support for iOS

## [2.1.3] - 2019-02-06

### Added

- Expose MParticleUser.incrementUserAttribute

## [2.1.2] - 2018-10-18

### Added

- Add react-native-mparticle.podspec

## [2.1.1] - 2018-08-25

### Fixed

- Fix IdentityType transformations

## [2.1.0] - 2018-07-27

### Added

- Add additional APIs for Attribution

### Fixed

- Fix Identity error cases

## [2.0.0] - 2018-03-19

Initial rewrite as a React Native module.

## [1.0.7] - 2018-02-27

### Changed

- Minor updates

## [1.0.6] - 2018-02-21

### Changed

- Minor updates

## [1.0.4] - 2017-11-28

### Changed

- Minor updates

## [1.0.3] - 2017-08-17

### Changed

- Initial release with core mParticle SDK integration

[unreleased]: https://github.com/mParticle/react-native-mparticle/compare/4.0.3...HEAD
[4.0.3]: https://github.com/mParticle/react-native-mparticle/compare/4.0.2...4.0.3
[4.0.2]: https://github.com/mParticle/react-native-mparticle/compare/4.0.1...4.0.2
[4.0.1]: https://github.com/mParticle/react-native-mparticle/compare/4.0.0...4.0.1
[4.0.0]: https://github.com/mParticle/react-native-mparticle/compare/3.4.0...4.0.0
[3.4.0]: https://github.com/mParticle/react-native-mparticle/compare/3.3.6...3.4.0
[3.3.6]: https://github.com/mParticle/react-native-mparticle/compare/3.3.5...3.3.6
[3.3.5]: https://github.com/mParticle/react-native-mparticle/compare/3.3.3...3.3.5
[3.3.4]: https://github.com/mParticle/react-native-mparticle/compare/3.3.3...3.3.4
[3.3.3]: https://github.com/mParticle/react-native-mparticle/compare/3.3.2...3.3.3
[3.3.2]: https://github.com/mParticle/react-native-mparticle/compare/3.3.1...3.3.2
[3.3.1]: https://github.com/mParticle/react-native-mparticle/compare/3.3.0...3.3.1
[3.3.0]: https://github.com/mParticle/react-native-mparticle/compare/3.2.0...3.3.0
[3.2.0]: https://github.com/mParticle/react-native-mparticle/compare/3.1.5...3.2.0
[3.1.5]: https://github.com/mParticle/react-native-mparticle/compare/3.1.4...3.1.5
[3.1.4]: https://github.com/mParticle/react-native-mparticle/compare/3.1.3...3.1.4
[3.1.3]: https://github.com/mParticle/react-native-mparticle/compare/3.1.2...3.1.3
[3.1.2]: https://github.com/mParticle/react-native-mparticle/compare/3.1.1...3.1.2
[3.1.1]: https://github.com/mParticle/react-native-mparticle/compare/3.1.0...3.1.1
[3.1.0]: https://github.com/mParticle/react-native-mparticle/compare/3.0.0...3.1.0
[3.0.0]: https://github.com/mParticle/react-native-mparticle/compare/2.9.2...3.0.0
[2.9.2]: https://github.com/mParticle/react-native-mparticle/compare/2.9.1...2.9.2
[2.9.1]: https://github.com/mParticle/react-native-mparticle/compare/2.9.0...2.9.1
[2.9.0]: https://github.com/mParticle/react-native-mparticle/compare/2.8.1...2.9.0
[2.8.1]: https://github.com/mParticle/react-native-mparticle/compare/2.8.0...2.8.1
[2.8.0]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.13...2.8.0
[2.7.13]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.12...v2.7.13
[2.7.12]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.11...v2.7.12
[2.7.11]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.10...v2.7.11
[2.7.10]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.9...v2.7.10
[2.7.9]: https://github.com/mParticle/react-native-mparticle/compare/2.7.8...v2.7.9
[2.7.8]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.7...2.7.8
[2.7.7]: https://github.com/mParticle/react-native-mparticle/compare/2.7.6...v2.7.7
[2.7.6]: https://github.com/mParticle/react-native-mparticle/compare/2.7.5...2.7.6
[2.7.5]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.4...2.7.5
[2.7.4]: https://github.com/mParticle/react-native-mparticle/compare/2.7.3...v2.7.4
[2.7.3]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.2...2.7.3
[2.7.2]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.1...v2.7.2
[2.7.1]: https://github.com/mParticle/react-native-mparticle/compare/v2.7.0...v2.7.1
[2.7.0]: https://github.com/mParticle/react-native-mparticle/compare/v2.6.2...v2.7.0
[2.6.2]: https://github.com/mParticle/react-native-mparticle/compare/v2.6.1...v2.6.2
[2.6.1]: https://github.com/mParticle/react-native-mparticle/compare/v2.6.0...v2.6.1
[2.6.0]: https://github.com/mParticle/react-native-mparticle/compare/v2.5.0...v2.6.0
[2.5.0]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.13...v2.5.0
[2.4.13]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.12...v2.4.13
[2.4.12]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.11...v2.4.12
[2.4.11]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.10...v2.4.11
[2.4.10]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.9...v2.4.10
[2.4.9]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.8...v2.4.9
[2.4.8]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.7...v2.4.8
[2.4.7]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.5...v2.4.7
[2.4.6]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.5...v2.4.7
[2.4.5]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.3...v2.4.5
[2.4.4]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.3...v2.4.5
[2.4.3]: https://github.com/mParticle/react-native-mparticle/compare/2.4.2...v2.4.3
[2.4.2]: https://github.com/mParticle/react-native-mparticle/compare/2.4.1...2.4.2
[2.4.1]: https://github.com/mParticle/react-native-mparticle/compare/v2.4.0...2.4.1
[2.4.0]: https://github.com/mParticle/react-native-mparticle/compare/v2.3.3...v2.4.0
[2.3.3]: https://github.com/mParticle/react-native-mparticle/compare/v2.3.2...v2.3.3
[2.3.2]: https://github.com/mParticle/react-native-mparticle/compare/2.3.1...v2.3.2
[2.3.1]: https://github.com/mParticle/react-native-mparticle/compare/2.3.0...2.3.1
[2.3.0]: https://github.com/mParticle/react-native-mparticle/compare/2.2.3...2.3.0
[2.2.3]: https://github.com/mParticle/react-native-mparticle/compare/2.2.2...2.2.3
[2.2.2]: https://github.com/mParticle/react-native-mparticle/compare/2.2.1...2.2.2
[2.2.1]: https://github.com/mParticle/react-native-mparticle/compare/2.2.0...2.2.1
[2.2.0]: https://github.com/mParticle/react-native-mparticle/compare/2.1.3...2.2.0
[2.1.3]: https://github.com/mParticle/react-native-mparticle/compare/2.1.2...2.1.3
[2.1.2]: https://github.com/mParticle/react-native-mparticle/compare/2.1.1...2.1.2
[2.1.1]: https://github.com/mParticle/react-native-mparticle/compare/2.1.0...2.1.1
[2.1.0]: https://github.com/mParticle/react-native-mparticle/compare/2.0.0...2.1.0
[2.0.0]: https://github.com/mParticle/react-native-mparticle/compare/1.0.7...2.0.0
[1.0.7]: https://github.com/mParticle/react-native-mparticle/compare/1.0.6...1.0.7
[1.0.6]: https://github.com/mParticle/react-native-mparticle/compare/1.0.4...1.0.6
[1.0.4]: https://github.com/mParticle/react-native-mparticle/compare/1.0.3...1.0.4
[1.0.3]: https://github.com/mParticle/react-native-mparticle/releases/tag/1.0.3
