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
    final landscape =
        MediaQuery.sizeOf(context).aspectRatio > 1.1 &&
        MediaQuery.sizeOf(context).width >= 600;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          titleSpacing: 18,
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Mặc Ổn Không?',
              style: TextStyle(
                fontFamily: 'serif',
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                fontSize: 29,
                letterSpacing: -1.4,
                color: cobalt,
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
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!landscape) UploadBanner(onTap: _uploadGarment),
                        if (app.photo != null) _photoBanner(context),
                        if (!landscape) const SizedBox(height: 24),
                        Text(
                          'Trang phục mẫu',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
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
                _body(context),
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
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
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
              style: TextStyle(color: scheme.onSecondaryContainer),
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

  Widget _body(BuildContext context) {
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
    final visible = [
      for (final g in garments)
        if (_category == null || g.category == _category) g,
    ];
    if (visible.isEmpty) {
      return const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Chưa có mẫu áo nào trong nhóm này.'),
          ),
        ),
      );
    }
    final width = MediaQuery.sizeOf(context).width - 36;
    final columns = (width / 225).ceil().clamp(2, 6);
    final tileWidth = (width - (columns - 1) * 12) / columns;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 16,
          crossAxisSpacing: 12,
          mainAxisExtent:
              tileWidth * 1.18 +
              12 +
              MediaQuery.textScalerOf(context).scale(42),
        ),
        itemCount: visible.length,
        itemBuilder: (context, i) =>
            _GarmentCard(garment: visible[i], onTap: () => _select(visible[i])),
      ),
    );
  }
}

class _GarmentCard extends StatelessWidget {
  const _GarmentCard({required this.garment, required this.onTap});

  final Garment garment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Xem ${garment.name}',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: PhotoFrame(
                  child: Hero(
                    tag: garment,
                    child: GarmentImage(garment.imageUrl),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              garment.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            Text(
              garment.material?.split(' (').first ??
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
