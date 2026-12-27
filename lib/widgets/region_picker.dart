import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../models.dart';
import '../providers.dart';
import 'form.dart';

/// Lembar pilihan wilayah di bawah [parent] (kosong = provinsi); bisa diketik untuk mencari.
Future<Region?> pickRegion(BuildContext context, String title, String parent) => showModalBottomSheet<Region>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _RegionSheet(title, parent),
    );

class _RegionSheet extends ConsumerStatefulWidget {
  const _RegionSheet(this.title, this.parent);

  final String title;
  final String parent;

  @override
  ConsumerState<_RegionSheet> createState() => _RegionSheetState();
}

class _RegionSheetState extends ConsumerState<_RegionSheet> {
  String _query = '';

  Widget _message(String text, {VoidCallback? retry}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: formText),
            if (retry != null) FormLink('Coba lagi', onTap: retry),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final regions = ref.watch(regionsProvider(widget.parent));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: LabeledField(
              widget.title,
              TextField(
                autofocus: true,
                autocorrect: false,
                textCapitalization: TextCapitalization.words,
                decoration: formDecoration('Ketik untuk mencari', suffix: const Icon(Icons.search)),
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              ),
            ),
          ),
          Expanded(
            child: regions.when(
              skipLoadingOnRefresh: false,
              loading: () => const Center(child: CircularProgressIndicator(color: formGreen)),
              error: (e, _) => _message(Api.message(e), retry: () => ref.invalidate(regionsProvider(widget.parent))),
              data: (all) {
                final found = [for (final r in all) if (r.name.toLowerCase().contains(_query)) r];
                if (found.isEmpty) return _message('Tidak ditemukan.');
                return ListView.builder(
                  itemCount: found.length,
                  itemBuilder: (c, i) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(found[i].name),
                    onTap: () => Navigator.pop(c, found[i]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
