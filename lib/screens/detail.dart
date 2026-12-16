import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import '../theme.dart';
import 'confirm.dart';
import 'photo.dart';

class GarmentScreen extends StatelessWidget {
  const GarmentScreen({super.key, required this.garment});

  final Garment garment;

  void _tryOn(BuildContext context) {
    app.selectGarment(garment);
    // With a photo already chosen in this session, go straight to the side-by-side confirmation.
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            app.photo == null ? const PhotoScreen() : const ConfirmScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(garment.isOutfit ? 'Chi tiết bộ đồ' : 'Chi tiết áo'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    SizedBox(
                      height:
                          MediaQuery.sizeOf(context).height *
                          (garment.isOutfit ? .62 : .48),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: garment.isOutfit ? 310 / 485 : 4 / 5,
                          child: PhotoFrame(
                            background: paper,
                            radius: 10,
                            child: Hero(
                              tag: garment,
                              child: GarmentImage(garment.imageUrl),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      categoryLabels[garment.category] ?? garment.category,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(garment.name, style: display(24)),
                    const SizedBox(height: 12),
                    // Rows seeded before these fields existed may have no text yet.
                    Text(
                      garment.description ?? 'Chưa có mô tả cho mẫu áo này.',
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (!garment.isOutfit || garment.material != null) ...[
                      const SizedBox(height: 8),
                      const Divider(height: 24),
                      Text(
                        'Chất liệu: ${garment.material ?? 'đang cập nhật'}',
                        style: muted,
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _tryOn(context),
                icon: const Icon(Icons.checkroom, size: 18),
                label: Text(garment.isOutfit ? 'Thử bộ này' : 'Thử áo này'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
