export type WrapperRouteKeyProvider = () => string | null | undefined;

let currentWrapperRouteKey: string | undefined;
let wrapperRouteKeyProvider: WrapperRouteKeyProvider | undefined;

function normalizeWrapperRouteKey(
  routeKey: string | null | undefined
): string | undefined {
  return typeof routeKey === 'string' && routeKey.trim().length > 0
    ? routeKey
    : undefined;
}

export function setCurrentWrapperRouteKey(
  routeKey: string | null | undefined
): void {
  currentWrapperRouteKey = normalizeWrapperRouteKey(routeKey);
  wrapperRouteKeyProvider = undefined;
}

export function setWrapperRouteKeyProvider(
  provider: WrapperRouteKeyProvider | undefined
): void {
  wrapperRouteKeyProvider = provider;
}

export function getWrapperRouteKeyProvider() {
  return wrapperRouteKeyProvider;
}

export function getCurrentWrapperRouteKey(): string | undefined {
  if (wrapperRouteKeyProvider !== undefined) {
    return normalizeWrapperRouteKey(wrapperRouteKeyProvider());
  }
  return currentWrapperRouteKey;
}

/** Whether navigation shows a route that has not been reported yet. */
export function isWrapperRoutePending(): boolean {
  return (
    wrapperRouteKeyProvider !== undefined &&
    getCurrentWrapperRouteKey() !== currentWrapperRouteKey
  );
}
