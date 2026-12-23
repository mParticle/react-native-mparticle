import type { TurboModule } from 'react-native';
import { TurboModuleRegistry } from 'react-native';

type ColorMode = string;

type RoktAttributeValue = string | number | boolean;

type CacheConfig = {
  readonly cacheDurationInSeconds?: number;
  readonly cacheAttributes?: { [key: string]: string };
};

type RoktConfigType = {
  readonly colorMode?: ColorMode;
  readonly cacheConfig?: CacheConfig;
};

export interface Spec extends TurboModule {
  selectPlacements(
    identifier: string,
    attributes?: { [key: string]: RoktAttributeValue },
    placeholders?: Array<string>,
    roktConfig?: RoktConfigType,
    fontFilesMap?: { [key: string]: string }
  ): void;

  selectPlacementsForWrapperRoute(
    identifier: string,
    attributes?: { [key: string]: RoktAttributeValue },
    placeholders?: Array<string>,
    roktConfig?: RoktConfigType,
    fontFilesMap?: { [key: string]: string },
    routeKey?: string
  ): void;

  purchaseFinalized(
    placementId: string,
    catalogItemId: string,
    success: boolean
  ): void;

  selectShoppableAds(
    identifier: string,
    attributes: { [key: string]: RoktAttributeValue },
    roktConfig?: RoktConfigType
  ): void;

  close(): Promise<void>;

  setSessionId(sessionId: string): Promise<void>;

  getSessionId(): Promise<string | null>;
}

export default TurboModuleRegistry.getEnforcing<Spec>('RNMPRokt');
