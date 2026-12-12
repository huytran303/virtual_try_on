import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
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
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Text('Bạn muốn thử gì?', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 12),
                    RadioGroup<TryScope>(
                      groupValue: scope,
                      onChanged: (value) => setState(() {
                        scope = value!;
                        error = null;
                      }),
                      child: Column(
                        children: [
                          for (final item in TryScope.values)
                            RadioListTile<TryScope>(
                              value: item,
                              enabled: !picking,
                              contentPadding: EdgeInsets.zero,
                              title: Text(item.choice),
                              dense: true,
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 24),
                    Text(switch (scope) {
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
                              borderRadius: BorderRadius.circular(8),
                              child: InkWell(
                                onTap: picking ? null : () => pick(slot),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        height: 160,
                                        child: photos[slot] == null
                                            ? Icon(
                                                Icons
                                                    .add_photo_alternate_outlined,
                                                size: 36,
                                                color:
                                                    theme.colorScheme.primary,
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
                    if (error != null) ErrorNote(error!),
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
