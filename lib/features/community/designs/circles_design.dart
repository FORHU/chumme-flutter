import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/sheets.dart';

/// The Circles tab's interchangeable designs. The picker lists them in this
/// order; [main] is the shipping one.
enum CirclesDesign {
  main('Design (main)', 'The heat globe with callouts'),
  design01('Design 01', 'Minimalist globe with an "In view" carousel'),
  design02('Design 02', 'Search header, stronger heat, top regions when zoomed out'),
  design03('Design 03', 'Living globe: trending, regions and a spotlight card');

  const CirclesDesign(this.label, this.subtitle);

  final String label;
  final String subtitle;
}

/// Which design the Circles tab shows. Kept for the session only: these are
/// side-by-side placeholders, not a user setting.
final circlesDesignProvider = NotifierProvider<CirclesDesignNotifier, CirclesDesign>(
  CirclesDesignNotifier.new,
);

class CirclesDesignNotifier extends Notifier<CirclesDesign> {
  @override
  CirclesDesign build() => CirclesDesign.main;

  void select(CirclesDesign design) => state = design;
}

/// The designs, as a sheet; picking one switches the tab to it.
Future<void> showCirclesDesignPicker(BuildContext context, WidgetRef ref) async {
  final current = ref.read(circlesDesignProvider);
  final picked = await showChummeSheet<CirclesDesign>(
    context,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Designs', style: Theme.of(context).textTheme.titleLarge),
        ),
        for (final design in CirclesDesign.values)
          ListTile(
            leading: const Icon(PhosphorIconsRegular.swatches),
            title: Text(design.label),
            subtitle: Text(design.subtitle),
            trailing: design == current ? const Icon(PhosphorIconsBold.check) : null,
            selected: design == current,
            onTap: () => Navigator.of(context).pop(design),
          ),
        const SizedBox(height: 8),
      ],
    ),
  );
  if (picked != null) ref.read(circlesDesignProvider.notifier).select(picked);
}
