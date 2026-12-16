import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import 'outfit.dart';
import '../theme.dart';
import 'upload_banner.dart';
import 'account.dart';
import 'auth.dart';
import 'detail.dart';
import 'history.dart';
import 'photo.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  List<Garment>? _garments;
  String? _error;
  String? _category; // null = all

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final garments = await app.api.garments();
      if (mounted) {
        setState(() {
          _garments = garments;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.code);
    }
  }

  Future<void> _select(Garment garment) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => GarmentScreen(garment: garment)));
    _load(); // the catalog may have changed while the user was away (e.g. a garment was hidden)
  }

  void _uploadGarment() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const OutfitScreen()));
  }

  Future<void> _openHistory() async {
    if (!app.loggedIn) {
      final ok = await Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (ok != true || !mounted) return;
    }
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final landscape =
        MediaQuery.sizeOf(context).aspectRatio > 1.1 &&
        MediaQuery.sizeOf(context).width >= 600;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          centerTitle: false,
          titleSpacing: 16,
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Mặc Ổn Không?',
              style: TextStyle(
                fontFamily: displayFont,
                fontWeight: FontWeight.w800,
                fontVariations: [FontVariation.weight(800)],
                fontStyle: FontStyle.italic,
                fontSize: 27,
                letterSpacing: -0.8,
                color: ink,
              ),
            ),
          ),
          actions: [
            if (landscape)
              TextButton.icon(
                onPressed: _uploadGarment,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Thử đồ của bạn'),
              ),
            IconButton(
              tooltip: 'Lịch sử thử đồ',
              icon: const Icon(Icons.history),
              onPressed: _openHistory,
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: app.loggedIn ? 'Tài khoản' : 'Đăng nhập / Đăng ký',
              icon: Icon(
                app.loggedIn ? Icons.account_circle : Icons.person_outline,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => app.loggedIn
                      ? const AccountScreen()
                      : const LoginScreen(),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!landscape) UploadBanner(onTap: _uploadGarment),
                        if (app.photo != null) _photoBanner(context),
                        if (!landscape || app.photo != null)
                          const SizedBox(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Trang phục mẫu',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            if (_garments != null)
                              Text(
                                '${visible.length} mẫu',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FilterStrip(
                          labels: categoryLabels,
                          selected: _category,
                          onChanged: (value) =>
                              setState(() => _category = value),
                        ),
                      ],
                    ),
                  ),
                ),
                _body(context, visible),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 16, 0, 0),
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.memory(
              app.photo!,
              width: 44,
              height: 56,
              fit: BoxFit.cover,
              cacheWidth: 132,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Đang dùng ảnh của bạn.',
              style: TextStyle(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const PhotoScreen(photoOnly: true),
              ),
            ),
            child: const Text('Đổi ảnh'),
          ),
        ],
      ),
    );
  }

  List<Garment> get _visible {
    final all = _garments ?? const <Garment>[];
    if (_category != null) {
      return all.where((g) => g.category == _category).toList();
    }
    // Mix complete looks with individual pieces, keeping server order within each group.
    final women = all.where((g) => g.category == 'WOMEN_OUTFIT').iterator;
    final men = all.where((g) => g.category == 'MEN_OUTFIT').iterator;
    final tops = all.where((g) => !g.isOutfit).iterator;
    final result = <Garment>[];
    while (result.length < all.length) {
      if (women.moveNext()) result.add(women.current);
      if (men.moveNext()) result.add(men.current);
      if (tops.moveNext()) result.add(tops.current);
      if (tops.moveNext()) result.add(tops.current);
    }
    return result;
  }

  Widget _body(BuildContext context, List<Garment> visible) {
    final garments = _garments;
    if (garments == null) {
      if (_error == null) {
        return const SliverToBoxAdapter(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErrorNote(_error!),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: () {
                    setState(() => _error = null);
                    _load();
                  },
                  child: const Text('Tải lại danh mục'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (visible.isEmpty) {
      return const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Chưa có trang phục trong nhóm này.'),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.crossAxisExtent / 225).ceil().clamp(
            2,
            6,
          );
          return SliverList.separated(
            itemCount: (visible.length / columns).ceil(),
            separatorBuilder: (_, _) => const SizedBox(height: 20),
            itemBuilder: (context, index) {
              final row = visible.skip(index * columns).take(columns).toList();
              final ratio = row.any((g) => g.isOutfit) ? 310 / 485 : 4 / 5;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < columns; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: i < row.length
                          ? _GarmentCard(
                              garment: row[i],
                              ratio: ratio,
                              onTap: () => _select(row[i]),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _GarmentCard extends StatelessWidget {
  final double ratio;
  const _GarmentCard({
    required this.ratio,
    required this.garment,
    required this.onTap,
  });

  final Garment garment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Xem ${garment.name}',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: ratio,
              child: PhotoFrame(
                background: paper,
                child: Hero(
                  tag: garment,
                  child: GarmentImage(garment.imageUrl),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              garment.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontSize: 14),
            ),
            Text(
              (garment.isOutfit ? null : garment.material?.split(' (').first) ??
                  categoryLabels[garment.category] ??
                  garment.category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
