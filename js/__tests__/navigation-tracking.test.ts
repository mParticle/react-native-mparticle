const mockNativeMParticle: {
  logScreenEvent: jest.Mock;
  reportWrapperRoute: jest.Mock;
} = {
  logScreenEvent: jest.fn(),
  reportWrapperRoute: jest.fn(),
};

const mockNativeMPRokt: {
  selectPlacements: jest.Mock;
  selectPlacementsForWrapperRoute?: jest.Mock;
} = {
  selectPlacements: jest.fn(),
  selectPlacementsForWrapperRoute: jest.fn(),
};

jest.mock(
  'react-native',
  () => ({
    NativeModules: {
      RNMParticle: mockNativeMParticle,
      RNMPRokt: mockNativeMPRokt,
    },
    Platform: { OS: 'ios' },
    TurboModuleRegistry: {
      getEnforcing: jest.fn((name: string) =>
        name === 'RNMPRokt' ? mockNativeMPRokt : mockNativeMParticle
      ),
      get: jest.fn((name: string) =>
        name === 'RNMPRokt' ? mockNativeMPRokt : mockNativeMParticle
      ),
    },
  }),
  { virtual: true }
);

jest.mock('../rokt/rokt-layout-view', () => ({
  __esModule: true,
  default: {},
}));

import {
  Rokt,
  createReactNavigationScreenTrackingHandlers,
  logScreenEvent,
  reportWrapperRoute,
} from '../index';

describe('React Navigation auto-screen tracking helpers', () => {
  beforeEach(() => {
    mockNativeMParticle.reportWrapperRoute = jest.fn();
    mockNativeMPRokt.selectPlacementsForWrapperRoute = jest.fn();
    jest.clearAllMocks();
    reportWrapperRoute('Reset', null, null);
    jest.clearAllMocks();
  });

  it('reports per-instance route.key across repeated screen names and pop-back', async () => {
    let currentRoute: { key?: string; name?: string } | undefined = {
      key: 'Checkout-1',
      name: 'Checkout',
    };
    const handlers = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => currentRoute,
    });

    handlers.onReady();
    currentRoute = { key: 'Checkout-2', name: 'Checkout' };
    handlers.onStateChange();
    currentRoute = { key: 'Checkout-1', name: 'Checkout' };
    handlers.onStateChange();

    expect(mockNativeMParticle.reportWrapperRoute.mock.calls).toEqual([
      ['Checkout', 'Checkout-1', null],
      ['Checkout', 'Checkout-2', null],
      ['Checkout', 'Checkout-1', null],
    ]);

    await Rokt.selectPlacements('CheckoutPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'CheckoutPlacement',
      {},
      undefined,
      {},
      undefined,
      'Checkout-1'
    );
  });

  it('never forwards route.params automatically and supports explicit getRouteAttributes', () => {
    const route = {
      key: 'OrderConfirmation-9',
      name: 'OrderConfirmation',
      params: {
        email: 'synthetic@example.com',
        orderId: 'order-synthetic-1',
      },
    };
    const navigationRef = { getCurrentRoute: () => route };

    createReactNavigationScreenTrackingHandlers(navigationRef).onReady();
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'OrderConfirmation',
      'OrderConfirmation-9',
      null
    );

    mockNativeMParticle.reportWrapperRoute.mockClear();
    createReactNavigationScreenTrackingHandlers(navigationRef, {
      getScreenName: r => `Screen:${r.name}`,
      getRouteAttributes: () => ({ step: 'done', optional: null }),
    }).onReady();
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Screen:OrderConfirmation',
      'OrderConfirmation-9',
      { step: 'done', optional: '' }
    );
  });

  it('passes null routeKey when route.key is missing or blank without falling back to name or params', async () => {
    let currentRoute: {
      key?: string;
      name?: string;
      params?: Record<string, unknown>;
    } = { key: 'Prev-1', name: 'Prev' };
    const handlers = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => currentRoute,
    });

    handlers.onReady();
    mockNativeMParticle.reportWrapperRoute.mockClear();

    currentRoute = {
      key: '   ',
      name: 'Checkout',
      params: { id: 'synthetic-id' },
    };
    handlers.onStateChange();

    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Checkout',
      null,
      null
    );

    await Rokt.selectPlacements('CheckoutPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();

    mockNativeMParticle.reportWrapperRoute.mockClear();
    currentRoute = { name: 'Cart' };
    handlers.onStateChange();
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Cart',
      null,
      null
    );
  });

  it('skips native and clears active routeKey for null route or blank screen name', async () => {
    const skipCases: Array<{
      route: { key?: string; name?: string } | null;
      getScreenName?: () => string;
    }> = [
      { route: null },
      { route: { key: 'Empty-1', name: '   ' } },
      {
        route: { key: 'Mapped-1', name: 'Checkout' },
        getScreenName: () => '',
      },
    ];

    for (const skipCase of skipCases) {
      let currentRoute: { key?: string; name?: string } | null = {
        key: 'Checkout-1',
        name: 'Checkout',
      };
      const handlers = createReactNavigationScreenTrackingHandlers(
        { getCurrentRoute: () => currentRoute },
        skipCase.getScreenName
          ? { getScreenName: skipCase.getScreenName }
          : undefined
      );
      if (skipCase.getScreenName) {
        reportWrapperRoute('Checkout', 'Checkout-1', null);
      } else {
        handlers.onReady();
      }
      mockNativeMParticle.reportWrapperRoute.mockClear();
      mockNativeMPRokt.selectPlacements.mockClear();
      mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();

      currentRoute = skipCase.route;
      handlers.onStateChange();
      expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();

      await Rokt.selectPlacements('Placement', {});
      expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).not.toHaveBeenCalled();
    }
  });

  it('wires onReady and onStateChange to navigationRef.getCurrentRoute()', () => {
    let currentRoute:
      | { key?: string; name?: string; params?: Record<string, unknown> }
      | undefined;
    const navigationRef = {
      getCurrentRoute: jest.fn(() => currentRoute),
    };

    const handlers = createReactNavigationScreenTrackingHandlers(navigationRef);

    handlers.onReady();
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();

    currentRoute = {
      key: 'Home-1',
      name: 'Home',
      params: { token: 'synthetic-token' },
    };
    handlers.onReady();

    currentRoute = { key: 'Home-2', name: 'Home' };
    handlers.onStateChange();

    expect(mockNativeMParticle.reportWrapperRoute.mock.calls).toEqual([
      ['Home', 'Home-1', null],
      ['Home', 'Home-2', null],
    ]);

    const nullRefHandlers = createReactNavigationScreenTrackingHandlers(null);
    expect(() => nullRefHandlers.onReady()).not.toThrow();
    expect(() => nullRefHandlers.onStateChange()).not.toThrow();
  });

  it('supports React object refs with current and clears routeKey on unmount cleanup', async () => {
    const refObject = {
      current: {
        getCurrentRoute: () => ({ key: 'Cart-7', name: 'Cart' }),
      },
    };
    const handlers = createReactNavigationScreenTrackingHandlers(refObject);

    handlers.onReady();
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Cart',
      'Cart-7',
      null
    );

    handlers.clearRouteKey();
    await Rokt.selectPlacements('CartPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });

  it('skips native and clears active routeKey when native lacks reportWrapperRoute', async () => {
    const handlers = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => ({ key: 'Checkout-1', name: 'Checkout' }),
    });
    reportWrapperRoute('Prev', 'Prev-1', null);
    delete (mockNativeMParticle as { reportWrapperRoute?: jest.Mock })
      .reportWrapperRoute;

    handlers.onStateChange();

    await Rokt.selectPlacements('Placement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });

  it('does not clear a newer container routeKey on stale unmount cleanup', async () => {
    const refA = { getCurrentRoute: () => ({ key: 'ScreenA-1', name: 'A' }) };
    const refB = { getCurrentRoute: () => ({ key: 'ScreenB-1', name: 'B' }) };
    const handlersA = createReactNavigationScreenTrackingHandlers(refA);
    const handlersB = createReactNavigationScreenTrackingHandlers(refB);

    handlersA.onReady();
    handlersB.onReady();
    handlersA.clearRouteKey();

    await Rokt.selectPlacements('Placement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'Placement',
      {},
      undefined,
      {},
      undefined,
      'ScreenB-1'
    );
  });

  it('reads live route.key when a child mount effect runs before onStateChange', async () => {
    let currentRoute: { key?: string; name?: string } | undefined = {
      key: 'ScreenA-1',
      name: 'A',
    };
    const navigationRef = {
      getCurrentRoute: jest.fn(() => currentRoute),
    };
    const handlers = createReactNavigationScreenTrackingHandlers(navigationRef);
    handlers.onReady();

    // Child B mounts and calls selectPlacements before onStateChange fires.
    currentRoute = { key: 'ScreenB-1', name: 'B' };
    await Rokt.selectPlacements('BPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'BPlacement',
      {},
      undefined,
      {},
      undefined,
      'ScreenB-1'
    );

    // Same screen name pushed again: must send the second instance's key.
    handlers.onStateChange();
    currentRoute = { key: 'ScreenB-2', name: 'B' };
    await Rokt.selectPlacements('B2Placement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'B2Placement',
      {},
      undefined,
      {},
      undefined,
      'ScreenB-2'
    );

    // Route with missing key must not fall back to the previous reported key.
    currentRoute = { name: 'NoKey' };
    await Rokt.selectPlacements('NoKeyPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);

    // Manual screen logging clears the live provider even while ref has a route.
    currentRoute = { key: 'ScreenB-2', name: 'B' };
    logScreenEvent('ManualScreen', null);
    await Rokt.selectPlacements('ManualPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(2);
  });

  it('does not clear a replacement handler sharing the same route.key', async () => {
    const ref = {
      getCurrentRoute: () => ({ key: 'Shared-1', name: 'Shared' }),
    };
    const oldHandlers = createReactNavigationScreenTrackingHandlers(ref);
    const newHandlers = createReactNavigationScreenTrackingHandlers(ref);

    oldHandlers.onReady();
    newHandlers.onReady();
    oldHandlers.clearRouteKey();

    await Rokt.selectPlacements('Placement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'Placement',
      {},
      undefined,
      {},
      undefined,
      'Shared-1'
    );
  });

  it('reports the focused leaf route for nested tabs inside a stack', async () => {
    // React Navigation's getCurrentRoute() walks nested navigator state to the leaf.
    const nestedState = {
      index: 1,
      routes: [
        { key: 'Onboarding-1', name: 'Onboarding' },
        {
          key: 'MainTabs-1',
          name: 'MainTabs',
          state: {
            index: 1,
            routes: [
              { key: 'HomeTab-1', name: 'HomeTab' },
              {
                key: 'AccountTab-2',
                name: 'AccountTab',
                params: { email: 'synthetic@example.com' },
              },
            ],
          },
        },
      ],
    };
    const resolveLeaf = (state: any): any => {
      const route = state.routes[state.index];
      return route?.state ? resolveLeaf(route.state) : route;
    };
    const navigationRef = {
      getCurrentRoute: jest.fn(() => resolveLeaf(nestedState)),
    };
    const handlers = createReactNavigationScreenTrackingHandlers(navigationRef);

    handlers.onReady();
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'AccountTab',
      'AccountTab-2',
      null
    );

    await Rokt.selectPlacements('AccountPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'AccountPlacement',
      {},
      undefined,
      {},
      undefined,
      'AccountTab-2'
    );
  });

  it('accepts untyped object and interface route params', () => {
    interface ProductParams {
      itemId: string;
    }
    const untypedRoute: {
      key: string;
      name: string;
      params?: Readonly<object | undefined>;
    } = {
      key: 'Details-1',
      name: 'Details',
      params: { itemId: 'synthetic-1' },
    };
    const typedRoute: {
      key: string;
      name: string;
      params: Readonly<ProductParams>;
    } = {
      key: 'Product-2',
      name: 'Product',
      params: { itemId: 'synthetic-2' },
    };
    const navigationRef = {
      getCurrentRoute: (): typeof untypedRoute | undefined => untypedRoute,
    };
    const typedRef = {
      getCurrentRoute: (): typeof typedRoute | undefined => typedRoute,
    };

    createReactNavigationScreenTrackingHandlers(navigationRef).onReady();
    createReactNavigationScreenTrackingHandlers(typedRef).onReady();

    expect(mockNativeMParticle.reportWrapperRoute.mock.calls).toEqual([
      ['Details', 'Details-1', null],
      ['Product', 'Product-2', null],
    ]);
  });

  it('reports live route.key when wired via addListener state callback', async () => {
    let currentRoute: { key?: string; name?: string } = {
      key: 'ScreenA-1',
      name: 'A',
    };
    const listeners: Array<() => void> = [];
    const navigationRef = {
      getCurrentRoute: jest.fn(() => currentRoute),
      addListener: (_event: 'state', cb: () => void) => {
        listeners.push(cb);
        return () => {
          const idx = listeners.indexOf(cb);
          if (idx >= 0) {
            listeners.splice(idx, 1);
          }
        };
      },
    };
    const handlers = createReactNavigationScreenTrackingHandlers(navigationRef);
    const unsubscribe = navigationRef.addListener(
      'state',
      handlers.onStateChange
    );

    listeners.forEach(cb => cb());
    currentRoute = { key: 'ScreenB-1', name: 'B' };
    await Rokt.selectPlacements('BPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'BPlacement',
      {},
      undefined,
      {},
      undefined,
      'ScreenB-1'
    );

    listeners.forEach(cb => cb());
    currentRoute = { key: 'ScreenB-2', name: 'B' };
    await Rokt.selectPlacements('B2Placement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'B2Placement',
      {},
      undefined,
      {},
      undefined,
      'ScreenB-2'
    );

    unsubscribe();
    handlers.clearRouteKey();
  });

  it('omits live route.key for screens excluded by getScreenName before onStateChange', async () => {
    let currentRoute: { key?: string; name?: string } = {
      key: 'Allowed-1',
      name: 'Allowed',
    };
    const excludedValues: Array<string | null | undefined> = [
      null,
      undefined,
      '',
      '   ',
    ];
    let excludedResult: string | null | undefined = null;
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => currentRoute },
      {
        getScreenName: r => {
          if (r.name === 'Excluded') {
            return excludedResult;
          }
          return r.name;
        },
      }
    );

    handlers.onReady();

    let excludedIndex = 0;
    for (const value of excludedValues) {
      excludedIndex += 1;
      excludedResult = value;
      currentRoute = { key: `Excluded-${excludedIndex}`, name: 'Excluded' };
      mockNativeMPRokt.selectPlacements.mockClear();
      mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();

      await Rokt.selectPlacements('ExcludedPlacement', {});
      expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).not.toHaveBeenCalled();
    }

    // Subsequent included screen still correlates before onStateChange.
    currentRoute = { key: 'Allowed-2', name: 'Allowed' };
    await Rokt.selectPlacements('AllowedPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'AllowedPlacement',
      {},
      undefined,
      {},
      undefined,
      'Allowed-2'
    );
  });

  it('omits live route.key for blank or missing route.name before onStateChange', async () => {
    let currentRoute: { key?: string; name?: string } = {
      key: 'Allowed-1',
      name: 'Allowed',
    };
    const handlers = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => currentRoute,
    });

    handlers.onReady();

    for (const route of [
      { key: 'BlankName-1', name: '   ' },
      { key: 'MissingName-1' },
    ]) {
      currentRoute = route;
      mockNativeMPRokt.selectPlacements.mockClear();
      mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();

      await Rokt.selectPlacements('Placement', {});
      expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).not.toHaveBeenCalled();
    }

    currentRoute = { key: 'Allowed-2', name: 'Allowed' };
    await Rokt.selectPlacements('AllowedPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'AllowedPlacement',
      {},
      undefined,
      {},
      undefined,
      'Allowed-2'
    );
  });

  it('omits live route.key and skips getScreenName when native lacks reportWrapperRoute', async () => {
    const getScreenName = jest.fn((r: { name?: string }) => r.name);
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => ({ key: 'Allowed-1', name: 'Allowed' }) },
      { getScreenName }
    );

    handlers.onReady();
    getScreenName.mockClear();
    delete (mockNativeMParticle as { reportWrapperRoute?: jest.Mock })
      .reportWrapperRoute;

    await Rokt.selectPlacements('UnsupportedPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
    expect(getScreenName).not.toHaveBeenCalled();
  });

  it('skips getScreenName when the current route has no usable key', async () => {
    const getScreenName = jest.fn((r: { name?: string }) => r.name);
    let currentRoute: { key?: string; name?: string } = {
      key: 'Allowed-1',
      name: 'Allowed',
    };
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => currentRoute },
      { getScreenName }
    );

    handlers.onReady();
    getScreenName.mockClear();

    currentRoute = { key: '   ', name: 'Allowed' };
    await Rokt.selectPlacements('KeylessPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
    expect(getScreenName).not.toHaveBeenCalled();
  });

  it('falls back to unkeyed placement and recovers after getScreenName throws', async () => {
    let currentRoute: { key?: string; name?: string } = {
      key: 'Allowed-1',
      name: 'Allowed',
    };
    let shouldThrow = false;
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => currentRoute },
      {
        getScreenName: r => {
          if (shouldThrow) {
            throw new Error('screen name lookup failed');
          }
          return r.name;
        },
      }
    );

    handlers.onReady();
    shouldThrow = true;

    await Rokt.selectPlacements('ThrownPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();

    shouldThrow = false;
    currentRoute = { key: 'Allowed-2', name: 'Allowed' };
    await Rokt.selectPlacements('RecoveredPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'RecoveredPlacement',
      {},
      undefined,
      {},
      undefined,
      'Allowed-2'
    );
  });

  it('guards against re-entrant placements and ownership changes in getScreenName', async () => {
    let clearInsideMapper = false;
    let triggerReentrant = false;
    const clearRef: { current?: () => void } = {};
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => ({ key: 'Allowed-1', name: 'Allowed' }) },
      {
        getScreenName: r => {
          if (triggerReentrant) {
            triggerReentrant = false;
            void Rokt.selectPlacements('InnerPlacement', {});
          }
          if (clearInsideMapper) {
            clearRef.current?.();
          }
          return r.name;
        },
      }
    );
    clearRef.current = handlers.clearRouteKey;

    handlers.onReady();

    triggerReentrant = true;
    await Rokt.selectPlacements('OuterPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledWith(
      'InnerPlacement',
      {},
      undefined,
      {},
      undefined
    );
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'OuterPlacement',
      {},
      undefined,
      {},
      undefined,
      'Allowed-1'
    );

    mockNativeMPRokt.selectPlacements.mockClear();
    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    clearInsideMapper = true;
    await Rokt.selectPlacements('ClearedPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });
});
