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

import { Rokt, logScreenEvent, reportWrapperRoute } from '../index';

describe('reportWrapperRoute and Rokt routeKey forwarding', () => {
  beforeEach(() => {
    mockNativeMParticle.reportWrapperRoute = jest.fn();
    mockNativeMPRokt.selectPlacementsForWrapperRoute = jest.fn();
    jest.clearAllMocks();
    reportWrapperRoute('Reset', null, null);
    jest.clearAllMocks();
  });

  it('normalizes attributes and forwards reportWrapperRoute', () => {
    const attributes = { section: null, step: 2 };

    reportWrapperRoute('Checkout', 'Checkout-1', attributes);

    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Checkout',
      'Checkout-1',
      { section: '', step: 2 }
    );
    const forwarded = mockNativeMParticle.reportWrapperRoute.mock.calls[0][2];
    expect(forwarded).not.toBe(attributes);
    expect(attributes.section).toBeNull();
  });

  it('forwards the active routeKey via selectPlacementsForWrapperRoute', async () => {
    reportWrapperRoute('Checkout', 'Checkout-42', null);

    await Rokt.selectPlacements('CheckoutPlacement', { email: 'a@b.c' });

    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).toHaveBeenCalledWith(
      'CheckoutPlacement',
      { email: 'a@b.c' },
      undefined,
      {},
      undefined,
      'Checkout-42'
    );
    expect(mockNativeMPRokt.selectPlacements).not.toHaveBeenCalled();
  });

  it('falls back to 5-arg selectPlacements when native lacks selectPlacementsForWrapperRoute', async () => {
    delete mockNativeMPRokt.selectPlacementsForWrapperRoute;
    reportWrapperRoute('Checkout', 'Checkout-42', null);

    await Rokt.selectPlacements('CheckoutPlacement', { email: 'a@b.c' });

    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(mockNativeMPRokt.selectPlacements.mock.calls[0]).toHaveLength(5);
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledWith(
      'CheckoutPlacement',
      { email: 'a@b.c' },
      undefined,
      {},
      undefined
    );
  });

  it('no-ops reportWrapperRoute and falls back to 5-arg selectPlacements when both new native methods are absent', async () => {
    reportWrapperRoute('Previous', 'Prev-1', null);
    delete mockNativeMParticle.reportWrapperRoute;
    delete mockNativeMPRokt.selectPlacementsForWrapperRoute;

    expect(() =>
      reportWrapperRoute('Checkout', 'Checkout-42', { step: 1 })
    ).not.toThrow();

    await Rokt.selectPlacements('CheckoutPlacement', { email: 'a@b.c' });

    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(mockNativeMPRokt.selectPlacements.mock.calls[0]).toHaveLength(5);
    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledWith(
      'CheckoutPlacement',
      { email: 'a@b.c' },
      undefined,
      {},
      undefined
    );
  });

  it('clears routeKey and normalizes blank routeKey to null for native', async () => {
    reportWrapperRoute('Checkout', 'Checkout-42', null);
    reportWrapperRoute('Home', null, null);

    await Rokt.selectPlacements('HomePlacement', {});

    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(mockNativeMPRokt.selectPlacements.mock.calls[0]).toHaveLength(5);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();

    reportWrapperRoute('Checkout', 'Checkout-42', null);
    mockNativeMParticle.reportWrapperRoute.mockClear();
    reportWrapperRoute('Home', '   ', null);

    expect(mockNativeMParticle.reportWrapperRoute).toHaveBeenCalledWith(
      'Home',
      null,
      null
    );

    await Rokt.selectPlacements('HomePlacement', {});

    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(2);
    expect(mockNativeMPRokt.selectPlacements.mock.calls[1]).toHaveLength(5);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });

  it('clears routeKey and skips native when screenName is nullish or blank', async () => {
    reportWrapperRoute('Checkout', 'Checkout-42', null);
    mockNativeMParticle.reportWrapperRoute.mockClear();

    reportWrapperRoute(undefined as unknown as string, 'Next-1', null);
    reportWrapperRoute(null as unknown as string, 'Next-2', null);
    reportWrapperRoute('   ', 'Next-3', null);

    expect(mockNativeMParticle.reportWrapperRoute).not.toHaveBeenCalled();

    await Rokt.selectPlacements('HomePlacement', {});

    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(mockNativeMPRokt.selectPlacements.mock.calls[0]).toHaveLength(5);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });

  it('clears routeKey when manual logScreenEvent is called', async () => {
    reportWrapperRoute('Checkout', 'Checkout-42', null);
    logScreenEvent('ManualScreen');

    await Rokt.selectPlacements('ManualPlacement', {});

    expect(mockNativeMPRokt.selectPlacements).toHaveBeenCalledTimes(1);
    expect(mockNativeMPRokt.selectPlacements.mock.calls[0]).toHaveLength(5);
    expect(
      mockNativeMPRokt.selectPlacementsForWrapperRoute
    ).not.toHaveBeenCalled();
  });
});
