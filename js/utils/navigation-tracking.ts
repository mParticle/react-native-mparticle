import type { WrapperRouteKeyProvider } from './wrapper-route';

export interface NavigationRouteLike {
  /**
   * Unique per-instance route identifier provided by React Navigation (`route.key`).
   * Must not contain PII.
   */
  readonly key?: string;
  readonly name?: string;
  readonly params?: unknown;
}

export interface NavigationContainerRefLike {
  getCurrentRoute?: () => NavigationRouteLike | null | undefined;
  readonly current?: {
    getCurrentRoute?: () => NavigationRouteLike | null | undefined;
  } | null;
}

export interface NavigationScreenTrackingAttributes {
  [key: string]: string | number | boolean | null;
}

export interface ExpoRouterNavigationContainerRefLike {
  getCurrentRoute?: () => NavigationRouteLike | null | undefined;
  addListener?: (event: 'state', cb: () => void) => (() => void) | undefined;
}

/**
 * Formats Expo Router segments into a PII-free screen name such as `/product/[id]`.
 * Maps empty or blank-only arrays to `/` for the root screen and returns `null`
 * only for missing (`null`/`undefined`) or non-array input.
 */
export function formatExpoRouterSegments(
  segments: readonly string[] | null | undefined
): string | null {
  if (!Array.isArray(segments)) {
    return null;
  }
  const parts: string[] = [];
  for (const segment of segments) {
    if (typeof segment !== 'string') {
      continue;
    }
    const trimmed = segment.trim();
    const stripped = trimmed.replace(/^\/+|\/+$/g, '');
    const cleaned = stripped.trim();
    if (cleaned.length > 0) {
      parts.push(cleaned);
    }
  }
  return parts.length > 0 ? `/${parts.join('/')}` : '/';
}

export interface ReactNavigationScreenTrackingOptions {
  /**
   * Maps a navigation route to a screen name. Defaults to `route.name`.
   * Return a nullish or blank string to skip reporting the screen view while
   * keeping the route's own `routeKey` live for placement correlation.
   */
  getScreenName?: (route: NavigationRouteLike) => string | null | undefined;
  /**
   * Maps a navigation route to custom screen attributes.
   * `route.params` are never forwarded automatically because params often contain PII.
   */
  getRouteAttributes?: (
    route: NavigationRouteLike
  ) => NavigationScreenTrackingAttributes | null | undefined;
}

export interface ReactNavigationScreenTrackingHandlers {
  onReady: () => void;
  onStateChange: () => void;
  clearRouteKey: () => void;
}

export type ReportWrapperRouteFn = (
  screenName: string,
  routeKey: string | null,
  attributes: NavigationScreenTrackingAttributes | null
) => void;

/**
 * Extracts a safe per-instance route key from a navigation route.
 * Only non-blank `route.key` strings are accepted; `route.name` and `route.params`
 * are never used as a fallback because names collide across instances and params may contain PII.
 */
export function extractRouteKey(
  route: NavigationRouteLike | null | undefined
): string | null {
  if (route == null || typeof route.key !== 'string') {
    return null;
  }
  return route.key.trim().length > 0 ? route.key : null;
}

function resolveScreenName(
  route: NavigationRouteLike,
  options?: ReactNavigationScreenTrackingOptions
): string | null {
  const rawName = options?.getScreenName
    ? options.getScreenName(route)
    : route.name;
  return typeof rawName === 'string' && rawName.trim().length > 0
    ? rawName
    : null;
}

export function reportNavigationRouteWith(
  reportRoute: ReportWrapperRouteFn,
  clearRouteKey: () => void,
  route: NavigationRouteLike | null | undefined,
  options?: ReactNavigationScreenTrackingOptions,
  isSupported?: () => boolean
): boolean {
  if (route == null) {
    clearRouteKey();
    return false;
  }
  let screenName: string | null;
  let routeKey: string | null;
  let attributes: NavigationScreenTrackingAttributes | null;
  try {
    if (isSupported && !isSupported()) {
      clearRouteKey();
      return false;
    }
    screenName = resolveScreenName(route, options);
    if (screenName === null) {
      return false;
    }
    routeKey = extractRouteKey(route);
    const rawAttributes = options?.getRouteAttributes
      ? options.getRouteAttributes(route)
      : null;
    attributes = rawAttributes ?? null;
  } catch (err) {
    clearRouteKey();
    throw err;
  }
  reportRoute(screenName, routeKey, attributes);
  return true;
}

export interface WrapperRouteKeyProviderAccess {
  get: () => WrapperRouteKeyProvider | undefined;
  set: (provider: WrapperRouteKeyProvider | undefined) => void;
}

export function createNavigationScreenTrackingHandlersWith(
  reportRoute: ReportWrapperRouteFn,
  clearRouteKey: () => void,
  navigationRef: NavigationContainerRefLike | null | undefined,
  options: ReactNavigationScreenTrackingOptions | undefined,
  isSupported: () => boolean,
  keyProviderAccess: WrapperRouteKeyProviderAccess
): ReactNavigationScreenTrackingHandlers {
  const resolveNavigator = ():
    | { getCurrentRoute?: () => NavigationRouteLike | null | undefined }
    | null
    | undefined =>
    typeof navigationRef?.getCurrentRoute === 'function'
      ? navigationRef
      : navigationRef?.current;
  const keyProvider = (): string | null => {
    if (!isSupported()) {
      return null;
    }
    const routeKey = extractRouteKey(resolveNavigator()?.getCurrentRoute?.());
    return keyProviderAccess.get() === keyProvider ? routeKey : null;
  };
  const clearIfOwned = (): void => {
    if (keyProviderAccess.get() === keyProvider) {
      clearRouteKey();
    }
  };
  const reportCurrentRoute = (): void => {
    const route = resolveNavigator()?.getCurrentRoute?.();
    const priorProvider = keyProviderAccess.get();
    const reported = reportNavigationRouteWith(
      reportRoute,
      clearRouteKey,
      route,
      options,
      isSupported
    );
    if (
      reported ||
      (isSupported() &&
        (route == null || keyProviderAccess.get() === priorProvider))
    ) {
      keyProviderAccess.set(keyProvider);
    }
  };
  return {
    onReady: reportCurrentRoute,
    onStateChange: reportCurrentRoute,
    clearRouteKey: clearIfOwned,
  };
}
