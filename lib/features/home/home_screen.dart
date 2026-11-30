import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/template.dart';
import '../../data/providers.dart';
import '../export/export_sheet.dart';
import 'widgets/banner_ad_slot.dart';
import 'widgets/quota_chip.dart';
import 'widgets/template_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  static const _tags = ['Trending', 'Travel', 'Beat sync', 'Slideshow', 'Product', 'Cinematic'];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
        ref.read(feedProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() { _scroll.dispose(); _search.dispose(); _debounce?.cancel(); super.dispose(); }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400),
        () => ref.read(feedProvider.notifier).refresh(query: v));
  }

  void _useTemplate(VideoTemplate t) {
    // TODO: push the media-picker route; user fills t.slotCount placeholders,
    // then the editor opens with the template's timeline JSON prefilled.
    Navigator.of(context).pushNamed('/template-fill', arguments: t);
  }

  void _openQuota() => showModalBottomSheet(
        context: context,
        backgroundColor: Palette.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => ExportSheet(
          onExport: () => Navigator.pop(context),
          onWatchAd: () {/* RewardedAdController.show(...) */},
          onUpgrade: () => Navigator.of(context).pushNamed('/paywall'),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedProvider);
    final ctrl = ref.read(feedProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        actions: [QuotaChip(onTap: _openQuota)],
      ),
      body: RefreshIndicator(
        onRefresh: () async { ref.invalidate(quotaProvider); await ctrl.refresh(); },
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: _NewProjectBar(onTap: () => Navigator.of(context).pushNamed('/editor'))),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: _search,
                  onChanged: _onSearch,
                  decoration: InputDecoration(
                    hintText: 'Search templates',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Palette.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _tags.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final tag = _tags[i];
                    final selected = i == 0 ? feed.tag == null : feed.tag == tag;
                    return ChoiceChip(
                      label: Text(tag),
                      selected: selected,
                      selectedColor: Palette.violet,
                      backgroundColor: Palette.surface,
                      onSelected: (_) => ctrl.refresh(tag: i == 0 ? null : tag),
                    );
                  },
                ),
              ),
            ),
            if (feed.items.isEmpty && !feed.loading)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    feed.error != null
                        ? 'Could not load templates. Pull down to try again.'
                        : 'No templates match. Try a different search.',
                    style: const TextStyle(color: Palette.muted),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 9 / 14),
                  itemCount: feed.items.length,
                  itemBuilder: (_, i) => TemplateCard(template: feed.items[i], onUse: () => _useTemplate(feed.items[i])),
                ),
              ),
            if (feed.loading)
              const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))),
          ],
        ),
      ),
      bottomNavigationBar: const SafeArea(child: Align(heightFactor: 1, child: BannerAdSlot())),
    );
  }
}

class _NewProjectBar extends StatelessWidget {
  final VoidCallback onTap;
  const _NewProjectBar({required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: FilledButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.add),
          label: const Text('New project'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        ),
      );
}
