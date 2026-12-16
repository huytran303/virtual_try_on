import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import '../theme.dart';
import '../validators.dart';
import 'confirm.dart';
import 'photo.dart';

class OutfitScreen extends StatefulWidget {
  const OutfitScreen({super.key});

  @override
  State<OutfitScreen> createState() => _OutfitScreenState();
}

class _OutfitScreenState extends State<OutfitScreen> {
  TryScope scope = TryScope.outfit;
  final photos = <TryScope, Uint8List>{};
  bool picking = false;
  String? error;

  Future<void> pick(TryScope slot) async {
    if (picking) return;
    setState(() {
      picking = true;
      error = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      error = await validatePhoto(bytes);
      if (error == null) photos[slot] = bytes;
    } on PlatformException catch (e) {
      error = e.code == 'photo_access_denied'
          ? 'PHOTOS_DENIED'
          : 'PICKER_FAILED';
    } catch (_) {
      error = 'PICKER_FAILED';
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final split = scope == TryScope.separates;
    final slots = split ? [TryScope.top, TryScope.bottom] : [scope];
    final ready = !picking && slots.every(photos.containsKey);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn trang phục')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    for (final item in TryScope.values)
                      _ScopeTile(
                        item,
                        selected: item == scope,
                        onTap: picking
                            ? null
                            : () => setState(() {
                                scope = item;
                                error = null;
                              }),
                      ),
                    const SizedBox(height: 20),
                    Text(style: theme.textTheme.bodySmall, switch (scope) {
                      TryScope.outfit => 'Chọn một ảnh thấy rõ cả bộ, tốt nhất là ảnh người mẫu từ đầu đến chân.',
                      TryScope.separates =>
                        'Chọn một ảnh áo và một ảnh quần hoặc chân váy.',
                      _ => 'Chọn ảnh chụp rõ trang phục, không bị che khuất.',
                    }),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (final slot in slots) ...[
                          if (slot != slots.first) const SizedBox(width: 12),
                          Expanded(
                            child: Material(
                              color: theme.colorScheme.surfaceContainerHighest,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: picking ? null : () => pick(slot),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        height: photos[slot] == null ? 96 : 192,
                                        child: photos[slot] == null
                                            ? const Center(
                                                child: Icon(
                                                  Icons
                                                      .add_photo_alternate_outlined,
                                                  color: accent,
                                                  size: 36,
                                                ),
                                              )
                                            : Image.memory(
                                                photos[slot]!,
                                                fit: BoxFit.contain,
                                              ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        photos[slot] == null
                                            ? 'Chọn ảnh ${slot.shortName}'
                                            : 'Đổi ảnh ${slot.shortName}',
                                        style: theme.textTheme.titleSmall,
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      ErrorNote(error!),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: !ready
                    ? null
                    : () {
                        app.setGarmentPhoto(
                          photos[slots.first]!,
                          scope: scope,
                          bottom: split ? photos[TryScope.bottom] : null,
                        );
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => app.photo == null
                                ? const PhotoScreen()
                                : const ConfirmScreen(),
                          ),
                        );
                      },
                child: Text(
                  app.photo == null ? 'Chọn ảnh của bạn' : 'Xem lại ảnh',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScopeTile extends StatelessWidget {
  const _ScopeTile(this.scope, {required this.selected, required this.onTap});

  final TryScope scope;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 15),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    scope.choice,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: selected ? accent : ink,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 22,
                  color: selected ? accent : colors.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
