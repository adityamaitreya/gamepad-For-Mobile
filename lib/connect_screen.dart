import 'package:material_ui/material_ui.dart';

import 'hid_link.dart';

/// Walks through permission, Bluetooth and pairing until a laptop is connected.
class ConnectScreen extends StatelessWidget {
  const ConnectScreen({
    super.key,
    required this.link,
    required this.state,
    required this.onEditLayout,
  });

  final HidLink link;
  final LinkState state;
  final VoidCallback onEditLayout;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Gamepad', style: text.headlineMedium),
                  const SizedBox(height: 8),
                  ..._content(context, text),
                  if (state.supported) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: onEditLayout,
                        icon: const Icon(Icons.tune),
                        label: const Text('Edit button layout'),
                      ),
                    ),
                  ],
                  if (state.error case final error?) ...[
                    const SizedBox(height: 16),
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, TextTheme text) {
    if (!state.supported) {
      return const [
        Text(
          "This phone's Bluetooth can't act as a game controller, so the app "
          "won't work here. The manufacturer has left out the feature it needs.",
        ),
      ];
    }
    if (!state.permission) {
      return _step(
        'Allow the Nearby devices permission so this phone can connect to your '
            'laptop as a controller.',
        'Allow',
        link.requestPermission,
      );
    }
    if (!state.bluetoothOn) {
      return _step(
        'Bluetooth is off.',
        'Turn on Bluetooth',
        link.enableBluetooth,
      );
    }
    if (!state.registered) {
      return const [Text('Starting gamepad mode…')];
    }
    if (state.connection == HostConnection.connecting) {
      return [
        Text('Connecting to ${state.hostName}…'),
        const SizedBox(height: 16),
        const LinearProgressIndicator(),
      ];
    }
    return [
      if (state.hosts.isNotEmpty) ...[
        const Text('Choose a laptop to connect to.'),
        const SizedBox(height: 8),
        for (final host in state.hosts)
          Card(
            child: ListTile(
              leading: const Icon(Icons.laptop),
              title: Text(host.name),
              trailing: const Text('Connect'),
              onTap: () => link.connect(host),
            ),
          ),
        const SizedBox(height: 16),
      ],
      ..._step(
        'To add a laptop, tap the button, then open Bluetooth settings on the '
            'laptop and pair with this phone. Keep this app open while you do it.',
        'Pair a new laptop',
        link.makeDiscoverable,
      ),
    ];
  }

  List<Widget> _step(String message, String action, VoidCallback onPressed) => [
    Text(message),
    const SizedBox(height: 16),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton(onPressed: onPressed, child: Text(action)),
    ),
  ];
}
