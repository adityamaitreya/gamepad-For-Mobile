import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'connect_screen.dart';
import 'edit_layout_screen.dart';
import 'hid_link.dart';
import 'pad_layout.dart';
import 'pad_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(GamepadApp(link: HidLink()));
}

class GamepadApp extends StatefulWidget {
  const GamepadApp({super.key, required this.link});

  final HidLink link;

  @override
  State<GamepadApp> createState() => _GamepadAppState();
}

class _GamepadAppState extends State<GamepadApp> {
  PadLayout _layout = const PadLayout();

  HidLink get link => widget.link;

  @override
  void initState() {
    super.initState();
    link.loadLayout().then((saved) {
      if (mounted) setState(() => _layout = PadLayout.decode(saved));
    });
  }

  void _editLayout(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => EditLayoutScreen(
        initial: _layout,
        onSave: (layout) {
          link.saveLayout(layout.encode());
          setState(() => _layout = layout);
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gamepad',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F8CFF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF101216),
      ),
      home: StreamBuilder<LinkState>(
        stream: link.states,
        initialData: const LinkState(),
        builder: (context, snapshot) {
          final state = snapshot.requireData;
          return state.connection == HostConnection.connected
              ? PadScreen(
                  hostName: state.hostName ?? 'Laptop',
                  layout: _layout,
                  onReport: link.send,
                  onEditLayout: () => _editLayout(context),
                  onDisconnect: link.disconnect,
                )
              : ConnectScreen(
                  link: link,
                  state: state,
                  onEditLayout: () => _editLayout(context),
                );
        },
      ),
    );
  }
}
