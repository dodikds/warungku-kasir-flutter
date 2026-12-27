import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/printer.dart';
import '../widgets/logout.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsScreen> {
  late Future<(List<dynamic>, String?)> _printers = _load();

  Future<(List<dynamic>, String?)> _load() async => (await Printer.devices(), await Printer.selected());

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pengaturan')),
        body: Column(children: [
          const ListTile(title: Text('Printer struk'), subtitle: Text('Pasangkan printer di pengaturan Bluetooth ponsel terlebih dahulu.')),
          Expanded(
            child: FutureBuilder(
              future: _printers,
              builder: (context, s) {
                if (s.hasError) return Center(child: Text('${s.error}'));
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                final (devices, selected) = s.data!;
                return ListView(children: [
                  if (devices.isEmpty) const Center(child: Text('Tidak ada perangkat.')),
                  for (final d in devices)
                    ListTile(
                      title: Text(d.name as String),
                      subtitle: Text(d.macAdress as String),
                      trailing: d.macAdress == selected ? const Icon(Icons.check) : null,
                      onTap: () async {
                        await Printer.select(d.macAdress as String);
                        if (mounted) {
                          setState(() {
                            _printers = _load();
                          });
                        }
                      },
                    ),
                ]);
              },
            ),
          ),
          ListTile(leading: const Icon(Icons.logout), title: const Text('Keluar'), onTap: () => confirmLogout(context, ref)),
        ]),
      );
}
