import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';

import 'auth.dart';
import 'job.dart';
import 'photo.dart';

/// Shows both inputs side by side. Nothing is sent (and no credit is spent) until "Thử áo này" is pressed.
class ConfirmScreen extends StatefulWidget {
  const ConfirmScreen({super.key});

  @override
  State<ConfirmScreen> createState() => _ConfirmScreenState();
}

class _ConfirmScreenState extends State<ConfirmScreen> {
  bool _submitting = false;
  String? _error;

  static const _garmentGone = {
    'GARMENT_NOT_FOUND',
    'GARMENT_UNAVAILABLE',
    'GARMENT_IMAGE_MISSING',
    'GARMENT_REQUIRED',
  };

  Future<void> _submit() async {
    if (_submitting) return; // ignore rapid repeated taps
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      // The same key is sent on every retry of this photo + garment, so the server never creates a second job.
      final job = await withAuth(
        context,
        () => app.api.createTryOn(
          app.photo!,
          app.garment?.id,
          app.attemptKey,
          garmentPhoto: app.garmentPhoto,
          scope: app.scope,
          bottomPhoto: app.bottomPhoto,
        ),
      );
      if (job == null || !mounted) {
        return; // login was cancelled; inputs stay as they are
      }
      app.jobCreated(job);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => JobScreen(jobId: job.id, initial: job),
        ),
      );
    } on ApiException catch (e) {
      if (e.code == 'IDEMPOTENCY_KEY_REUSED') app.newAttempt();
      if (mounted) setState(() => _error = e.code);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final garment = app.garment, photo = app.photo;
    final garmentPhoto = app.garmentPhoto;
    final hasGarment = garment != null || garmentPhoto != null;
    if (!hasGarment || photo == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Xác nhận thử đồ')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ErrorNote(
              hasGarment ? 'IMAGE_REQUIRED' : 'GARMENT_REQUIRED',
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Xác nhận thử đồ')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 8),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _Labeled(
                                'Ảnh của bạn',
                                Image.memory(photo, fit: BoxFit.contain),
                                'Đổi ảnh',
                                _submitting
                                    ? null
                                    : () => Navigator.of(context)
                                          .pushReplacement(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  const PhotoScreen(),
                                            ),
                                          ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _Labeled(
                                garmentPhoto != null
                                    ? app.scope.label
                                    : garment!.name,
                                app.bottomPhoto != null
                                    ? Column(
                                        children: [
                                          Expanded(
                                            child: Image.memory(
                                              garmentPhoto!,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Expanded(
                                            child: Image.memory(
                                              app.bottomPhoto!,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ],
                                      )
                                    : garmentPhoto != null
                                    ? Image.memory(
                                        garmentPhoto,
                                        fit: BoxFit.contain,
                                      )
                                    : GarmentImage(garment!.imageUrl),
                                app.needsFullBody ? 'Đổi đồ' : 'Đổi áo',
                                _submitting
                                    ? null
                                    : () => Navigator.of(context)
                                          .popUntil((route) => route.isFirst),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_error != null)
                ErrorNote(_error!)
              else
                Text(
                  'Ảnh AI mô phỏng để bạn xem kiểu dáng và cách phối, không thay cho việc thử thật.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              const SizedBox(height: 12),
              if (_garmentGone.contains(_error))
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: Text(
                    app.needsFullBody ? 'Chọn bộ khác' : 'Chọn áo khác',
                  ),
                )
              else
                FilledButton(
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 12),
                            Text('Đang gửi ảnh…'),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.checkroom, size: 18),
                            const SizedBox(width: 8),
                            Text(
                              _error == null
                                  ? (app.needsFullBody
                                        ? 'Thử đồ'
                                        : 'Thử áo này')
                                  : 'Thử lại',
                            ),
                          ],
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled(this.label, this.image, this.action, this.onChange);
  final String action;
  final VoidCallback? onChange;

  final String label;
  final Widget image;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AspectRatio(aspectRatio: .72, child: PhotoFrame(child: image)),
        const SizedBox(height: 12),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        TextButton(onPressed: onChange, child: Text(action)),
      ],
    );
  }
}
