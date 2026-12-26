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
  close: jest.Mock;
} = {
  selectPlacements: jest.fn(),
  selectPlacementsForWrapperRoute: jest.fn(),
  close: jest.fn(),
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

  it('skips native reporting for null route or blank screen name while keeping routeKey on untracked pages', async () => {
    const skipCases: Array<{
      route: { key?: string; name?: string } | null;
      getScreenName?: () => string;
      expectedKey?: string;
    }> = [
      { route: null },
      { route: { key: 'Empty-1', name: '   ' }, expectedKey: 'Empty-1' },
      {
        route: { key: 'Mapped-1', name: 'Checkout' },
        getScreenName: () => '',
        expectedKey: 'Mapped-1',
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
      if (skipCase.expectedKey) {
        expect(
          mockNativeMPRokt.selectPlacementsForWrapperRoute
        ).toHaveBeenCalledWith(
          'Placement',
          {},
          undefined,
          {},
          undefined,
          skipCase.expectedKey
        );
        expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
      } else {
        expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
        expect(
          mockNativeMPRokt.selectPlacementsForWrapperRoute
        ).not.toHaveBeenCalled();
      }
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

  it('installs live key on cold start with null route and ignores stale owner clear', async () => {
    const stateA: { route?: { key?: string; name?: string } } = {};
    const handlersB = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => ({ key: 'ContainerB-1', name: 'B' }),
    });
    const handlersA = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => stateA.route,
    });

    handlersB.onReady();
    // Container A mounts with route == null before its first route appears.
    handlersA.onStateChange();
    // Stale unmount cleanup from Container B must not clear Container A.
    handlersB.clearRouteKey();

    stateA.route = { key: 'ContainerA-1', name: 'A' };
    await Rokt.selectPlacements('ColdStartPlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'ColdStartPlacement',
      {},
      undefined,
      {},
      undefined,
      'ContainerA-1'
    );
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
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

  it('keeps live route.key for screens excluded by getScreenName without calling the mapper', async () => {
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
    const getScreenName = jest.fn((r: { name?: string }) => {
      if (r.name === 'Excluded') {
        return excludedResult;
      }
      return r.name;
    });
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => currentRoute },
      { getScreenName }
    );

    handlers.onReady();
    getScreenName.mockClear();

    let excludedIndex = 0;
    for (const value of excludedValues) {
      excludedIndex += 1;
      excludedResult = value;
      const expectedKey = `Excluded-${excludedIndex}`;
      currentRoute = { key: expectedKey, name: 'Excluded' };
      mockNativeMParticle.reportWrapperRoute.mockClear();
      mockNativeMPRokt.selectPlacements.mockClear();
      mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();

      handlers.onStateChange();
      expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();

      getScreenName.mockClear();
      await Rokt.selectPlacements('ExcludedPlacement', {});
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).toHaveBeenCalledWith(
        'ExcludedPlacement',
        {},
        undefined,
        {},
        undefined,
        expectedKey
      );
      expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
      expect(getScreenName).not.toHaveBeenCalled();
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

  it('keeps live route.key for blank or missing route.name before onStateChange', async () => {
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
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).toHaveBeenCalledWith(
        'Placement',
        {},
        undefined,
        {},
        undefined,
        route.key
      );
      expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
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

  it('does not invoke getScreenName during key lookup even when mapper throws', async () => {
    let currentRoute: { key?: string; name?: string } = {
      key: 'Allowed-1',
      name: 'Allowed',
    };
    const getScreenName = jest.fn((r: { key?: string; name?: string }) => {
      if (r.key === 'Throwing-1') {
        throw new Error('screen name lookup failed');
      }
      return r.name;
    });
    const handlers = createReactNavigationScreenTrackingHandlers(
      { getCurrentRoute: () => currentRoute },
      { getScreenName }
    );

    handlers.onReady();
    getScreenName.mockClear();
    currentRoute = { key: 'Throwing-1', name: 'Throwing' };

    await Rokt.selectPlacements('ThrowingRoutePlacement', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'ThrowingRoutePlacement',
      {},
      undefined,
      {},
      undefined,
      'Throwing-1'
    );
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(getScreenName).not.toHaveBeenCalled();
  });

  it('defers selectPlacements one turn while a nested navigator opens and sends the leaf route key', async () => {
    let currentRoute: { key?: string; name?: string } | undefined = {
      key: 'Home-1',
      name: 'Home',
    };
    const handlers = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => currentRoute,
    });
    handlers.onReady();

    const cases: Array<{
      unreadyRoute: { key?: string; name?: string } | undefined;
      leafKey: string;
    }> = [
      {
        unreadyRoute: { key: 'MainTabs-1', name: 'MainTabs' },
        leafKey: 'FirstTab-1',
      },
      { unreadyRoute: undefined, leafKey: 'FirstTab-2' },
    ];
    for (const testCase of cases) {
      mockNativeMPRokt.selectPlacements.mockClear();
      mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
      currentRoute = testCase.unreadyRoute;

      const pending = Rokt.selectPlacements('TabPlacement', {});
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).not.toHaveBeenCalled();
      expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();

      await Promise.resolve();
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).not.toHaveBeenCalled();
      expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();

      currentRoute = { key: testCase.leafKey, name: 'FirstTab' };
      handlers.onStateChange();

      await pending;
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).toHaveBeenCalledWith(
        'TabPlacement',
        {},
        undefined,
        {},
        undefined,
        testCase.leafKey
      );
      expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    }
  });

  it('still sends a waiting selectPlacements call when close is called during deferral', async () => {
    let currentRoute: { key?: string; name?: string } = {
      key: 'Home-1',
      name: 'Home',
    };
    const handlers = createReactNavigationScreenTrackingHandlers({
      getCurrentRoute: () => currentRoute,
    });
    handlers.onReady();

    currentRoute = { key: 'MainTabs-1', name: 'MainTabs' };
    const pending = Rokt.selectPlacements('NextPagePlacement', {});
    await Rokt.close();

    currentRoute = { key: 'FirstTab-1', name: 'FirstTab' };
    handlers.onStateChange();

    await pending;
    expect(mockNativeMPRokt.close).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'NextPagePlacement',
      {},
      undefined,
      {},
      undefined,
      'FirstTab-1'
    );
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
  });
});
