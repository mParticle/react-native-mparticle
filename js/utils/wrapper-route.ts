let currentWrapperRouteKey: string | undefined;

export function setCurrentWrapperRouteKey(
  routeKey: string | null | undefined
): void {
  if (typeof routeKey === 'string' && routeKey.trim().length > 0) {
    currentWrapperRouteKey = routeKey;
  } else {
    currentWrapperRouteKey = undefined;
  }
}

export function getCurrentWrapperRouteKey(): string | undefined {
  return currentWrapperRouteKey;
}
