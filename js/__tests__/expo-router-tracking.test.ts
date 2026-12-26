const mockNativeMParticle: {
  logScreenEvent: jest.Mock;
  reportWrapperRoute?: jest.Mock;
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

import React, { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { act, create } from 'react-test-renderer';
import type { ReactTestRenderer } from 'react-test-renderer';
import MParticle, {
  Rokt,
  reportWrapperRoute,
  useExpoRouterScreenTracking,
} from '../index';
import type {
  ExpoRouterNavigationContainerRefLike,
  ReactNavigationScreenTrackingOptions,
} from '../utils/navigation-tracking';
import { formatExpoRouterSegments } from '../utils/navigation-tracking';

(global as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT =
  true;

type TestRoute = {
  key?: string;
  name?: string;
  params?: Record<string, unknown>;
};

type Segments = readonly string[] | null | undefined;

function createNavRef(initialRoute: TestRoute) {
  let route = initialRoute;
  const listeners = new Set<() => void>();
  return {
    getCurrentRoute: () => route,
    addListener: (_event: 'state', cb: () => void) => {
      listeners.add(cb);
      return () => {
        listeners.delete(cb);
      };
    },
    setRoute: (next: TestRoute) => {
      route = next;
    },
    emit: (next: TestRoute) => {
      route = next;
      listeners.forEach(cb => cb());
    },
    listenerCount: () => listeners.size,
  };
}

function createOlderModel(initialRoute: TestRoute, initialSegments: Segments) {
  const navRef = createNavRef(initialRoute);
  let storeSegments: Segments = initialSegments;

  function App({
    options,
  }: {
    options?: ReactNavigationScreenTrackingOptions;
  }) {
    const [segments, setSegments] = useState<Segments>(storeSegments);
    useEffect(() => {
      return navRef.addListener('state', () => setSegments(storeSegments));
    }, []);
    useExpoRouterScreenTracking(segments, navRef, options);
    return null;
  }

  return {
    navRef,
    App,
    navigate: (nextRoute: TestRoute, nextSegments: Segments) => {
      act(() => {
        storeSegments = nextSegments;
        navRef.emit(nextRoute);
      });
    },
  };
}

function createExpo58Model(initialRoute: TestRoute) {
  const navRef = createNavRef(initialRoute);

  function App({
    route,
    segments,
    version,
    options,
  }: {
    route: TestRoute;
    segments: Segments;
    version: number;
    options?: ReactNavigationScreenTrackingOptions;
  }) {
    const prevVersion = useRef(version);
    useLayoutEffect(() => {
      if (prevVersion.current !== version) {
        prevVersion.current = version;
        navRef.emit(route);
      }
    }, [route, version]);
    useExpoRouterScreenTracking(segments, navRef, options);
    return null;
  }

  return { navRef, App };
}

function DirectApp({
  segments,
  navRef,
  options,
  onChildMount,
}: {
  segments: Segments;
  navRef: ExpoRouterNavigationContainerRefLike | null | undefined;
  options?: ReactNavigationScreenTrackingOptions;
  onChildMount?: () => void;
}) {
  useExpoRouterScreenTracking(segments, navRef, options);
  return onChildMount
    ? React.createElement(ChildProbe, { onMount: onChildMount })
    : null;
}

function ChildProbe({ onMount }: { onMount: () => void }) {
  useEffect(() => {
    onMount();
  }, [onMount]);
  return null;
}

describe('formatExpoRouterSegments', () => {
  it('formats route segments as leading-slash PII-free patterns', () => {
    expect(formatExpoRouterSegments(['product', '[id]'])).toBe('/product/[id]');
    expect(formatExpoRouterSegments(['(tabs)', 'home'])).toBe('/(tabs)/home');
    expect(formatExpoRouterSegments([' /product/ ', '/[id]/'])).toBe(
      '/product/[id]'
    );
    expect(formatExpoRouterSegments(['index'])).toBe('/index');
    expect(formatExpoRouterSegments(['  product  ', '', '[id]'])).toBe(
      '/product/[id]'
    );
  });

  it('maps empty and blank-only arrays to / and returns null for missing input', () => {
    expect(formatExpoRouterSegments([])).toBe('/');
    expect(formatExpoRouterSegments([''])).toBe('/');
    expect(formatExpoRouterSegments(['   ', '/', '/   /'])).toBe('/');
    expect(formatExpoRouterSegments(null)).toBeNull();
    expect(formatExpoRouterSegments(undefined)).toBeNull();
    expect(
      formatExpoRouterSegments('home' as unknown as readonly string[])
    ).toBeNull();
  });
});

describe('useExpoRouterScreenTracking', () => {
  let tree: ReactTestRenderer | undefined;

  beforeEach(() => {
    mockNativeMParticle.reportWrapperRoute = jest.fn();
    mockNativeMPRokt.selectPlacementsForWrapperRoute = jest.fn();
    jest.clearAllMocks();
    reportWrapperRoute('Reset', null, null);
    jest.clearAllMocks();
  });

  afterEach(() => {
    if (tree) {
      act(() => {
        tree?.unmount();
      });
      tree = undefined;
    }
  });

  it('exports the hook as both a named export and on MParticle', () => {
    expect(MParticle.useExpoRouterScreenTracking).toBe(
      useExpoRouterScreenTracking
    );
  });

  it('mounts with root / and live route key without forwarding route.params', async () => {
    const navRef = createNavRef({
      key: 'home-1',
      name: 'index',
      params: { id: 'synthetic-42', email: 'synthetic@example.com' },
    });
    const onColdStartMount = jest.fn(() => {
      void Rokt.selectPlacements('MountPlacement', {});
    });

    act(() => {
      tree = create(
        React.createElement(DirectApp, {
          segments: [],
          navRef,
          onChildMount: onColdStartMount,
        })
      );
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledTimes(1);
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      '/',
      'home-1',
      null
    );
    await Promise.resolve();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'MountPlacement',
      {},
      undefined,
      {},
      undefined,
      'home-1'
    );

    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    let pendingNext: Promise<void> | undefined;
    const onNextMount = jest.fn(() => {
      pendingNext = Rokt.selectPlacements('NextPlacement', {});
    });
    navRef.setRoute({ key: 'product-1', name: 'product/[id]' });
    act(() => {
      tree?.update(
        React.createElement(DirectApp, {
          segments: [],
          navRef,
          onChildMount: onNextMount,
        })
      );
    });

    await pendingNext;
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'NextPlacement',
      {},
      undefined,
      {},
      undefined,
      'product-1'
    );
  });

  it('installs live key and falls back when parent sets route in layout', async () => {
    let route: TestRoute | undefined;
    const navRef: ExpoRouterNavigationContainerRefLike = {
      getCurrentRoute: () => route,
    };
    let pendingPlacement: Promise<void> | undefined;
    const onChildMount = () => {
      pendingPlacement = Rokt.selectPlacements('ParentLayoutMount', {});
    };

    function ParentContainer() {
      useLayoutEffect(() => {
        route = { key: 'home-1', name: 'index' };
      }, []);
      return React.createElement(DirectApp, {
        segments: [],
        navRef,
        onChildMount,
      });
    }

    act(() => {
      tree = create(React.createElement(ParentContainer));
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledTimes(1);
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      '/',
      'home-1',
      null
    );
    await pendingPlacement;
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'ParentLayoutMount',
      {},
      undefined,
      {},
      undefined,
      'home-1'
    );
  });

  it('keeps route key on cold start for excluded route', async () => {
    let route: TestRoute | undefined;
    const navRef: ExpoRouterNavigationContainerRefLike = {
      getCurrentRoute: () => route,
    };
    const options: ReactNavigationScreenTrackingOptions = {
      getScreenName: r => (r.name === 'excluded' ? null : '/home'),
    };
    let pendingPlacement: Promise<void> | undefined;
    const onChildMount = () => {
      pendingPlacement = Rokt.selectPlacements('ExcludedColdStart', {});
    };

    function ParentContainer() {
      useLayoutEffect(() => {
        route = { key: 'excluded-1', name: 'excluded' };
      }, []);
      return React.createElement(DirectApp, {
        segments: ['excluded'],
        navRef,
        options,
        onChildMount,
      });
    }

    act(() => {
      tree = create(React.createElement(ParentContainer));
    });
    await pendingPlacement;
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'ExcludedColdStart',
      {},
      undefined,
      {},
      undefined,
      'excluded-1'
    );
  });

  it('keeps route key on cold start when excluded as blank name', async () => {
    let route: TestRoute | undefined;
    const navRef: ExpoRouterNavigationContainerRefLike = {
      getCurrentRoute: () => route,
    };
    const options: ReactNavigationScreenTrackingOptions = {
      getScreenName: () => '   ',
    };
    let pendingPlacement: Promise<void> | undefined;
    const onChildMount = () => {
      pendingPlacement = Rokt.selectPlacements('BlankColdStart', {});
    };

    function ParentContainer() {
      useLayoutEffect(() => {
        route = { key: 'blank-1', name: 'index' };
      }, []);
      return React.createElement(DirectApp, {
        segments: [],
        navRef,
        options,
        onChildMount,
      });
    }

    act(() => {
      tree = create(React.createElement(ParentContainer));
    });
    await pendingPlacement;
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'BlankColdStart',
      {},
      undefined,
      {},
      undefined,
      'blank-1'
    );
  });

  it('reports replacement route when parent swaps route in layout', () => {
    let route: TestRoute = { key: 'old-1', name: 'old' };
    const navRef: ExpoRouterNavigationContainerRefLike = {
      getCurrentRoute: () => route,
    };

    function ParentContainer() {
      useLayoutEffect(() => {
        route = { key: 'new-2', name: 'new' };
      }, []);
      return React.createElement(DirectApp, { segments: [], navRef });
    }

    act(() => {
      tree = create(React.createElement(ParentContainer));
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenLastCalledWith(
      '/',
      'new-2',
      null
    );
  });

  it('tracks push, duplicate push, and pop with one report per step in older expo-router', () => {
    const model = createOlderModel({ key: 'home-1', name: 'index' }, []);

    const productSegs = ['product', '[id]'];
    act(() => {
      tree = create(React.createElement(model.App));
    });
    model.navigate({ key: 'product-1', name: 'product/[id]' }, productSegs);
    model.navigate({ key: 'product-2', name: 'product/[id]' }, productSegs);
    model.navigate({ key: 'product-1', name: 'product/[id]' }, productSegs);
    model.navigate({ key: 'home-1', name: 'index' }, []);

    expect(mockNativeMParticle.reportWrapperRoute?.mock.calls).toEqual([
      ['/', 'home-1', null],
      ['/product/[id]', 'product-1', null],
      ['/product/[id]', 'product-2', null],
      ['/product/[id]', 'product-1', null],
      ['/', 'home-1', null],
    ]);
  });

  it('reports matching screen names and keys across push, duplicate push, and pop in Expo Router 58', () => {
    const initialRoute = { key: 'home-1', name: 'index' };
    const model = createExpo58Model(initialRoute);

    const renderStep = (
      route: TestRoute,
      segments: Segments,
      version: number
    ) =>
      act(() => {
        const element = React.createElement(model.App, {
          route,
          segments,
          version,
        });
        if (tree) {
          tree.update(element);
        } else {
          tree = create(element);
        }
      });

    const segs = ['product', '[id]'];
    renderStep(initialRoute, [], 0);
    renderStep({ key: 'product-1', name: 'product/[id]' }, segs, 1);
    renderStep({ key: 'product-2', name: 'product/[id]' }, segs, 2);
    renderStep({ key: 'product-1', name: 'product/[id]' }, segs, 3);

    const calls = mockNativeMParticle.reportWrapperRoute?.mock.calls ?? [];
    const distinct = calls.filter(
      (call, idx) =>
        idx === 0 ||
        call[0] !== calls[idx - 1][0] ||
        call[1] !== calls[idx - 1][1]
    );
    expect(distinct).toEqual([
      ['/', 'home-1', null],
      ['/product/[id]', 'product-1', null],
      ['/product/[id]', 'product-2', null],
      ['/product/[id]', 'product-1', null],
    ]);
  });

  it('skips reporting and keeps active route key for missing segments', async () => {
    const navRef = createNavRef({ key: 'product-1', name: 'product/[id]' });

    act(() => {
      tree = create(
        React.createElement(DirectApp, {
          segments: ['product', '[id]'],
          navRef,
        })
      );
    });
    mockNativeMParticle.reportWrapperRoute?.mockClear();

    const missingInputs: Segments[] = [
      null,
      undefined,
      'product' as unknown as readonly string[],
    ];
    for (const missing of missingInputs) {
      act(() => {
        tree?.update(
          React.createElement(DirectApp, { segments: missing, navRef })
        );
      });
      expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
      await Rokt.selectPlacements('Placement', {});
    }

    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledTimes(3);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenLastCalledWith(
      'Placement',
      {},
      undefined,
      {},
      undefined,
      'product-1'
    );
  });

  it('skips reporting and keeps route key for missing segments even with getScreenName override', async () => {
    const navRef = createNavRef({ key: 'product-1', name: 'product/[id]' });
    const getScreenName = jest.fn(
      (route: { name?: string }) => `/override/${route.name}`
    );
    const options: ReactNavigationScreenTrackingOptions = { getScreenName };
    const missingInputs: Segments[] = [
      null,
      undefined,
      'product' as unknown as readonly string[],
    ];

    for (const missing of missingInputs) {
      mockNativeMParticle.reportWrapperRoute?.mockClear();
      mockNativeMPRokt.selectPlacements.mockClear();
      mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
      getScreenName.mockClear();

      act(() => {
        const element = React.createElement(DirectApp, {
          segments: missing,
          navRef,
          options,
        });
        if (tree) {
          tree.update(element);
        } else {
          tree = create(element);
        }
      });

      expect(getScreenName).not.toHaveBeenCalled();
      expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
      await Rokt.selectPlacements('MissingWithOverride', {});
      expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).toHaveBeenCalledWith(
        'MissingWithOverride',
        {},
        undefined,
        {},
        undefined,
        'product-1'
      );
    }
  });

  it('keeps route key on valid to missing transition across state ticks and resumes in Expo Router 58', async () => {
    const initialRoute = { key: 'home-1', name: 'index' };
    const model = createExpo58Model(initialRoute);
    const getScreenName = jest.fn(
      (route: { name?: string }) => `Custom:${route.name}`
    );
    const options: ReactNavigationScreenTrackingOptions = { getScreenName };

    const renderStep = (
      route: TestRoute,
      segments: Segments,
      version: number
    ) =>
      act(() => {
        const element = React.createElement(model.App, {
          route,
          segments,
          version,
          options,
        });
        if (tree) {
          tree.update(element);
        } else {
          tree = create(element);
        }
      });

    renderStep(initialRoute, [], 0);
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenLastCalledWith(
      'Custom:index',
      'home-1',
      null
    );

    mockNativeMParticle.reportWrapperRoute?.mockClear();
    mockNativeMPRokt.selectPlacements.mockClear();
    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    getScreenName.mockClear();

    renderStep({ key: 'home-1', name: 'index' }, null, 0);
    renderStep({ key: 'hidden-1', name: 'hidden' }, null, 1);
    renderStep({ key: 'hidden-2', name: 'hidden' }, undefined, 2);
    expect(getScreenName).not.toHaveBeenCalled();
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
    await Rokt.selectPlacements('SuppressedExpo58', {});
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'SuppressedExpo58',
      {},
      undefined,
      {},
      undefined,
      'hidden-2'
    );

    mockNativeMPRokt.selectPlacements.mockClear();
    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    renderStep(
      { key: 'product-1', name: 'product/[id]' },
      ['product', '[id]'],
      3
    );
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenLastCalledWith(
      'Custom:product/[id]',
      'product-1',
      null
    );
    await Rokt.selectPlacements('ResumedExpo58', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'ResumedExpo58',
      {},
      undefined,
      {},
      undefined,
      'product-1'
    );
  });

  it('keeps route key on valid to missing transition across state ticks and resumes in older expo-router', async () => {
    const model = createOlderModel({ key: 'home-1', name: 'index' }, [' ']);
    const getScreenName = jest.fn(
      (route: { name?: string }) => `Custom:${route.name}`
    );
    const options: ReactNavigationScreenTrackingOptions = { getScreenName };

    act(() => {
      tree = create(React.createElement(model.App, { options }));
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenLastCalledWith(
      'Custom:index',
      'home-1',
      null
    );

    mockNativeMParticle.reportWrapperRoute?.mockClear();
    mockNativeMPRokt.selectPlacements.mockClear();
    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    getScreenName.mockClear();

    model.navigate({ key: 'hidden-1', name: 'hidden' }, null);
    model.navigate({ key: 'hidden-2', name: 'hidden' }, undefined);
    expect(getScreenName).not.toHaveBeenCalled();
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
    await Rokt.selectPlacements('SuppressedOlder', {});
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'SuppressedOlder',
      {},
      undefined,
      {},
      undefined,
      'hidden-2'
    );

    mockNativeMPRokt.selectPlacements.mockClear();
    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    model.navigate({ key: 'product-1', name: 'product/[id]' }, [
      'product',
      '[id]',
    ]);
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenLastCalledWith(
      'Custom:product/[id]',
      'product-1',
      null
    );
    await Rokt.selectPlacements('ResumedOlder', {});
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'ResumedOlder',
      {},
      undefined,
      {},
      undefined,
      'product-1'
    );
  });

  it('keeps route key on late route with missing segments and leaves key untouched on null navRef', async () => {
    let route: TestRoute | undefined;
    const navRef: ExpoRouterNavigationContainerRefLike = {
      getCurrentRoute: () => route,
    };
    const getScreenName = jest.fn(() => '/override');
    let pendingPlacement: Promise<void> | undefined;
    const onChildMount = () => {
      pendingPlacement = Rokt.selectPlacements('MissingWithLateRoute', {});
    };

    reportWrapperRoute('Manual', 'manual-1', null);
    mockNativeMParticle.reportWrapperRoute?.mockClear();

    function ParentContainer() {
      useLayoutEffect(() => {
        route = { key: 'late-1', name: 'late' };
      }, []);
      return React.createElement(DirectApp, {
        segments: null,
        navRef,
        options: { getScreenName },
        onChildMount,
      });
    }

    act(() => {
      tree = create(React.createElement(ParentContainer));
    });
    await pendingPlacement;
    expect(getScreenName).not.toHaveBeenCalled();
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'MissingWithLateRoute',
      {},
      undefined,
      {},
      undefined,
      'late-1'
    );

    mockNativeMPRokt.selectPlacements.mockClear();
    mockNativeMPRokt.selectPlacementsForWrapperRoute?.mockClear();
    reportWrapperRoute('Manual', 'manual-2', null);
    mockNativeMParticle.reportWrapperRoute?.mockClear();
    act(() => {
      tree?.update(
        React.createElement(DirectApp, { segments: null, navRef: null })
      );
    });
    await Rokt.selectPlacements('MissingWithNullRef', {});
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'MissingWithNullRef',
      {},
      undefined,
      {},
      undefined,
      'manual-2'
    );
  });

  it('passes null routeKey when route.key is blank or missing', async () => {
    const navRef = createNavRef({ key: 'valid-1', name: 'home' });

    act(() => {
      tree = create(
        React.createElement(DirectApp, {
          segments: ['home'],
          navRef,
        })
      );
    });
    mockNativeMParticle.reportWrapperRoute?.mockClear();

    for (const nextRoute of [
      { key: '   ', name: 'product/[id]', params: { id: 'synthetic-1' } },
      { name: 'product/[id]' },
    ]) {
      act(() => {
        navRef.emit(nextRoute);
      });
      expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenLastCalledWith(
        '/home',
        null,
        null
      );
      mockNativeMPRokt.selectPlacements.mockClear();
      await Rokt.selectPlacements('Placement', {});
      expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
      expect(
        mockNativeMPRokt.selectPlacementsForWrapperRoute
      ).not.toHaveBeenCalled();
    }
  });

  it('supports getScreenName and getRouteAttributes overrides without re-reporting unchanged renders', async () => {
    const navRef = createNavRef({
      key: 'order-9',
      name: 'order/[id]',
      params: { email: 'synthetic@example.com' },
    });
    const makeOptions = () => ({
      prefix: 'Custom',
      getScreenName(route: { name?: string }) {
        return `${this.prefix}:${route.name}`;
      },
      getRouteAttributes: () => ({ step: 'done', optional: null }),
    });

    act(() => {
      tree = create(
        React.createElement(DirectApp, {
          segments: ['order', '[id]'],
          navRef,
          options: makeOptions(),
        })
      );
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Custom:order/[id]',
      'order-9',
      { step: 'done', optional: '' }
    );

    act(() => {
      tree?.update(
        React.createElement(DirectApp, {
          segments: ['order', '[id]'],
          navRef,
          options: makeOptions(),
        })
      );
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledTimes(1);
    expect(navRef.listenerCount()).toBe(1);

    act(() => {
      tree?.update(
        React.createElement(DirectApp, {
          segments: ['checkout'],
          navRef,
          options: { getScreenName: () => '   ' },
        })
      );
    });
    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledTimes(1);
    await Rokt.selectPlacements('Placement', {});
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'Placement',
      {},
      undefined,
      {},
      undefined,
      'order-9'
    );
  });

  it('switches navigationRef cleanly and unsubscribes and clears routeKey on unmount', async () => {
    const refA = createNavRef({ key: 'a-1', name: 'a' });
    const refB = createNavRef({ key: 'b-1', name: 'b' });

    act(() => {
      tree = create(
        React.createElement(DirectApp, { segments: ['a'], navRef: refA })
      );
    });
    expect(refA.listenerCount()).toBe(1);

    act(() => {
      tree?.update(
        React.createElement(DirectApp, { segments: ['b'], navRef: refB })
      );
    });
    expect(refA.listenerCount()).toBe(0);
    expect(refB.listenerCount()).toBe(1);
    expect(mockNativeMParticle.reportWrapperRoute?.mock.calls).toEqual([
      ['/a', 'a-1', null],
      ['/b', 'b-1', null],
    ]);

    act(() => {
      tree?.unmount();
    });
    tree = undefined;
    expect(refB.listenerCount()).toBe(0);
    await Rokt.selectPlacements('AfterUnmount', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });

  it('handles null ref and missing native reportWrapperRoute without throwing', async () => {
    act(() => {
      tree = create(
        React.createElement(DirectApp, { segments: ['home'], navRef: null })
      );
    });
    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();

    delete mockNativeMParticle.reportWrapperRoute;
    const navRef = createNavRef({ key: 'home-2', name: 'home' });
    act(() => {
      tree?.update(
        React.createElement(DirectApp, { segments: ['home'], navRef })
      );
    });
    await Rokt.selectPlacements('UnsupportedPlacement', {});
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });
});
