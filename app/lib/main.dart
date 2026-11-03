import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/constants/theme.dart';
import 'core/database/pos_database.dart';
import 'screens/home_shell.dart';
import 'state/pos_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final posDb = await PosDatabase.openDefault();
  final prefs = await SharedPreferences.getInstance();
  final provider = PosProvider(db: posDb, prefs: prefs);
  await provider.initialize();

  runApp(SimplePosApp(provider: provider));
}

class SimplePosApp extends StatefulWidget {
  final PosProvider provider;

  const SimplePosApp({
    super.key,
    required this.provider,
  });

  @override
  State<SimplePosApp> createState() => _SimplePosAppState();
}

class _SimplePosAppState extends State<SimplePosApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      widget.provider.flushDatabase();
    } else if (state == AppLifecycleState.resumed) {
      if (widget.provider.db.isOpen) {
        widget.provider.reloadFromDatabase();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<PosProvider>.value(
      value: widget.provider,
      child: MaterialApp(
        title: 'Simple POS',
        debugShowCheckedModeBanner: false,
        theme: PosTheme.themeData,
        home: const HomeShell(),
      ),
    );
  }
}
