import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'product.dart';

/// Top Ranking in the app (the owner, 2026-10-16: it had opened the website in the browser), as the website's
/// /rankings/: the best-stocked categories, each a card of its first products with #1, #2 and #3. Hot selling and
/// Most popular are the website's two orderings of what the catalogue holds (newest listings first, long-standing
/// first; src/lib/rankings.ts): there are no sales figures behind them and none are shown, nor any price.
class TopRankingScreen extends StatefulWidget {
  const TopRankingScreen({super.key});
  @override
  State<TopRankingScreen> createState() => _TopRankingScreenState();
}

/// A ranking card's category and its first products, each with its place (#1, #2, #3).
class RankGroup {
  RankGroup(this.id, this.name, this.parent, this.products);
  final String id, name;
  final String? parent;
  final List<(Product, int)> products;

  factory RankGroup.fromJson(Map<String, dynamic> m) => RankGroup(
        '${m['id']}',
        '${m['name']}'.trim(),
        (m['parentName'] as String?)?.trim(),
        ((m['products'] as List?) ?? const []).map((p) {
          final pm = p as Map<String, dynamic>;
          return (Product.fromJson(pm), (pm['rank'] as num?)?.toInt() ?? 0);
        }).where((e) => e.$1.imageUrl != null).toList(),
      );
}

/// A page of the ranking (/api/rankings/): its cards, and whether more follow.
Future<(List<RankGroup>, bool)> fetchRanking({required String tab, required int offset, int limit = 8, String? parentId}) async {
  final j = await Api.get('/rankings/', query: {'tab': tab, 'offset': '$offset', 'limit': '$limit', 'parentId': ?parentId}) as Map<String, dynamic>;
  final got = ((j['groups'] as List?) ?? const []).map((g) => RankGroup.fromJson(g as Map<String, dynamic>)).where((g) => g.products.isNotEmpty).toList();
  return (got, j['hasMore'] == true && got.isNotEmpty);
}

class _TopRankingScreenState extends State<TopRankingScreen> {
  String _tab = 'hot';
  String? _scope;
  List<CategoryNode> _families = [];
  final _groups = <RankGroup>[];
  final _scroll = ScrollController();
  bool _loading = false, _done = false;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 800) _next();
    });
    Catalogue.tree().then((t) {
      if (mounted) setState(() => _families = t.where((n) => !n.promotedCopy && isGridEligibleRoot(n)).toList());
    });
    _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    final mine = _seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (got, more) = await fetchRanking(tab: _tab, offset: _groups.length, parentId: _scope);
      if (mine != _seq || !mounted) return;
      setState(() {
        _groups.addAll(got);
        if (!more) _done = true;
      });
    } on ApiException catch (e) {
      if (mine == _seq && mounted) setState(() => _error = e.message);
    } finally {
      if (mine == _seq && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset({String? tab, String? scope, bool keepScope = true}) async {
    setState(() {
      _seq++;
      if (tab != null) _tab = tab;
      if (!keepScope) _scope = scope;
      _groups.clear();
      _done = false;
      _loading = false;
    });
    await _next();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: pageBar('Top Ranking'),
      body: AffhanRefresh(
        onRefresh: () => _reset(),
        child: CustomScrollView(controller: _scroll, physics: AffhanRefresh.physics, slivers: [
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF4D6), Color(0xFFFFFBF0), Colors.white]),
                border: Border.all(color: const Color(0x33F59E0B)),
              ),
              child: Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Top Ranking', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.s900, letterSpacing: -0.3)),
                    SizedBox(height: 6),
                    Text('The best-stocked categories in our sourcing catalogue, ranked, with a sample of what each one holds. Nothing here carries a price — ask us to quote on anything you see.', style: TextStyle(fontSize: 13, height: 1.45, color: C.s600)),
                  ]),
                ),
                const SizedBox(width: 10),
                Image.asset('assets/ways-in/ranking.webp', width: 64, height: 64),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
              child: RankTabs(tab: _tab, onTap: (t) => _reset(tab: t)),
            ),
          ),
          if (_families.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 52,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), children: [
                  _ScopeChip(label: 'All categories', on: _scope == null, onTap: () => _reset(keepScope: false)),
                  for (final f in _families) _ScopeChip(label: f.name, on: _scope == f.id, onTap: () => _reset(keepScope: false, scope: f.id)),
                ]),
              ),
            ),
          if (_error != null && _groups.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: EmptyState(icon: Icons.wifi_off_rounded, title: 'Could not load the ranking', text: _error!, action: 'Try again', onAction: () => _reset()))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              sliver: SliverList.separated(
                itemCount: _groups.isEmpty && !_done ? 4 : _groups.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) => i >= _groups.length ? const RankCardSkeleton() : RankCard(group: _groups[i], place: i + 1),
              ),
            ),
          SliverToBoxAdapter(child: _loading && _groups.isNotEmpty ? const LoadingRow() : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom)),
        ]),
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const _ScopeChip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: on,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          selectedColor: C.s900,
          backgroundColor: Colors.white,
          side: BorderSide(color: on ? C.s900 : C.s200),
          shape: const StadiumBorder(),
          labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.white : C.s700),
        ),
      );
}

/// The website's Hot selling / Most popular switch.
class RankTabs extends StatelessWidget {
  const RankTabs({super.key, required this.tab, required this.onTap});
  final String tab;
  final ValueChanged<String> onTap;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.s200)),
      child: Row(children: [
        for (final t in const [('hot', 'Hot selling'), ('popular', 'Most popular')])
          Expanded(
            child: GestureDetector(
              onTap: () => tab == t.$1 ? null : onTap(t.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tab == t.$1 ? C.brandDark : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                child: Text(t.$2, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: tab == t.$1 ? Colors.white : C.s600)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A ranking card: its place, the category (and where it sits), View all, and its first three with their medals.
class RankCard extends StatelessWidget {
  const RankCard({super.key, required this.group, required this.place});
  final RankGroup group;
  final int place;

  Future<void> _openCategory(BuildContext context) async {
    final node = findNode(await Catalogue.tree(), group.id);
    // Its page starts from the card's own three, so each tab's View all goes on from its card.
    if (node != null && context.mounted) openCategory(context, node, lead: group.products);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _openCategory(context),
          child: Row(children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: place <= 3 ? const Color(0xFFFFF4D6) : C.s100, borderRadius: BorderRadius.circular(8)),
              child: Text('$place', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: place <= 3 ? const Color(0xFFB45309) : C.s600)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: C.s900)),
                if (group.parent != null) Text('in ${group.parent}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.s500)),
              ]),
            ),
            const Text('View all', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.brandDark)),
            const Icon(Icons.chevron_right_rounded, size: 20, color: C.brandDark),
          ]),
        ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: i < group.products.length ? _Ranked(product: group.products[i].$1, rank: group.products[i].$2) : const SizedBox.shrink()),
          ],
        ]),
      ]),
    );
  }
}

class _Ranked extends StatelessWidget {
  const _Ranked({required this.product, required this.rank});
  final Product product;
  final int rank;

  static const _medals = {
    1: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
    2: [Color(0xFFCBD5E1), Color(0xFF94A3B8)],
    3: [Color(0xFFFDBA74), Color(0xFFEA580C)],
  };

  @override
  Widget build(BuildContext context) {
    final medal = _medals[rank] ?? const [C.s400, C.s500];
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: product))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(fit: StackFit.expand, children: [
            NetImg(product.imageUrl, width: 120, radius: 12),
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: LinearGradient(colors: medal), borderRadius: const BorderRadius.only(topLeft: Radius.circular(12), bottomRight: Radius.circular(10))),
                child: Text('$rank', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w600, color: C.s800)),
      ]),
    );
  }
}

/// The #1, #2, #3 medal in the corner of a ranked product's picture: gold, silver, bronze.
class RankMedal extends StatelessWidget {
  const RankMedal({super.key, required this.rank, this.radius = 12});
  final int rank;
  final double radius;
  static const _colours = {
    1: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
    2: [Color(0xFFCBD5E1), Color(0xFF94A3B8)],
    3: [Color(0xFFFDBA74), Color(0xFFEA580C)],
  };
  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: _colours[rank] ?? const [C.s400, C.s500]),
          borderRadius: BorderRadius.only(topLeft: Radius.circular(radius), bottomRight: const Radius.circular(10)),
        ),
        child: Text('$rank', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
      );
}

class RankCardSkeleton extends StatelessWidget {
  const RankCardSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Container(
        height: 210,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(height: 14, width: 160, decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 14),
          Expanded(child: Row(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: Container(decoration: BoxDecoration(color: C.tile, borderRadius: BorderRadius.circular(12))))]])),
        ]),
      );
}
