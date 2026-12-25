import 'package:flutter/services.dart';

enum HostConnection { disconnected, connecting, connected }

class Host {
  const Host(this.name, this.address);
  final String name;
  final String address;
}

/// What the Android side last reported.
class LinkState {
  const LinkState({
    this.supported = true,
    this.permission = false,
    this.bluetoothOn = false,
    this.registered = false,
    this.connection = HostConnection.disconnected,
    this.hostName,
    this.hostAddress,
    this.error,
    this.hosts = const [],
  });

  factory LinkState.fromMap(Map<Object?, Object?> map) => LinkState(
    supported: map['supported']! as bool,
    permission: map['permission']! as bool,
    bluetoothOn: map['bluetoothOn']! as bool,
    registered: map['registered']! as bool,
    connection: HostConnection.values.byName(map['connection']! as String),
    hostName: map['hostName'] as String?,
    hostAddress: map['hostAddress'] as String?,
    error: map['error'] as String?,
    hosts: [
      for (final h in (map['hosts']! as List).cast<Map<Object?, Object?>>())
        Host(h['name']! as String, h['address']! as String),
    ],
  );

  final bool supported;
  final bool permission;
  final bool bluetoothOn;

  /// True once Android has accepted this app as a HID device.
  final bool registered;
  final HostConnection connection;
  final String? hostName;
  final String? hostAddress;
  final String? error;

  /// Paired computers.
  final List<Host> hosts;
}

/// Bridge to HidGamepad.kt.
class HidLink {
  static const _state = EventChannel('gamepad/state');
  static const _control = MethodChannel('gamepad/control');
  static const _report = MethodChannel('gamepad/report');

  final Stream<LinkState> states = _state.receiveBroadcastStream().map(
    (event) => LinkState.fromMap(event as Map<Object?, Object?>),
  );

  void requestPermission() => _control.invokeMethod<void>('requestPermission');
  void enableBluetooth() => _control.invokeMethod<void>('enableBluetooth');
  void makeDiscoverable() => _control.invokeMethod<void>('makeDiscoverable');
  void connect(Host host) =>
      _control.invokeMethod<void>('connect', host.address);
  void disconnect() => _control.invokeMethod<void>('disconnect');

  /// The saved button layout, or null if it was never changed.
  Future<String?> loadLayout() => _control.invokeMethod<String>('loadLayout');
  void saveLayout(String layout) =>
      _control.invokeMethod<void>('saveLayout', layout);

  void send(Uint8List report) => _report.invokeMethod<void>('send', report);
}
