import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'product.dart';
import 'quote.dart';

final _count = NumberFormat.decimalPattern('en_US');

/// A category the search engine names, with how many products it holds.
class _Cat {
  const _Cat(this.id, this.name, {this.parent, this.image, this.total = 0, this.best = false});
  final String id, name;
  final String? parent, image;
  final int total;
  final bool best;
  static _Cat from(dynamic e) {
    final m = e as Map;
    final path = m['path'];
    return _Cat('${m['id']}', '${m['label'] ?? m['name']}'.trim(),
        parent: (m['parentName'] as String?)?.trim() ?? (path is List && path.isNotEmpty ? '${path.last}' : null),
        image: m['thumbnailUrl'] as String?,
        total: (m['total'] as num?)?.toInt() ?? 0,
        best: m['best'] == true);
  }
}

/// The search on the whole screen, the website's engine (SearchAssist): while typing, what it understood (a
/// spelling put right, a budget, a quantity), the products it would show, the categories and the completions;
/// before typing, the last searches and the popular categories; then the results, narrowed by category.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initial = ''});
  final String initial;
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _q = TextEditingController(text: widget.initial);
  Timer? _debounce;
  Map<String, dynamic>? _assist;
  List<String> _recent = [];
  List<Hint> _popular = [];
  List<CategoryNode>? _tree;
  String? _query;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _recent = p.getStringList('recent_searches') ?? []);
    });
    Catalogue.hints().then((h) => mounted ? setState(() => _popular = h) : null);
    Catalogue.tree().then((t) => mounted ? setState(() => _tree = t) : null);
    if (widget.initial.isNotEmpty) _suggest(widget.initial);
  }

  void _suggest(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (v.trim().length < 2) return setState(() => _assist = null);
      try {
        final j = await Api.get('/search/suggestions/', query: {'q': v.trim()}) as Map<String, dynamic>;
        if (mounted && _q.text == v) setState(() => _assist = j);
      } catch (_) {}
    });
  }

  Future<void> _go(String q) async {
    q = q.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    final p = await SharedPreferences.getInstance();
    _recent = [q, ..._recent.where((r) => r.toLowerCase() != q.toLowerCase())].take(10).toList();
    await p.setStringList('recent_searches', _recent);
    setState(() {
      _q.text = q;
      _query = q;
    });
  }

  Future<void> _openCategory(String id) async {
    final node = findNode(await Catalogue.tree(), id);
    if (node != null && mounted) openCategory(context, node);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Container(
          height: 40,
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.only(left: 14, right: 4),
          decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.brand, width: 1.4)),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _q,
                autofocus: widget.initial.isEmpty,
                textInputAction: TextInputAction.search,
                onChanged: (v) {
                  setState(() => _query = null);
                  _suggest(v);
                },
                onTap: () => setState(() => _query = null),
                onSubmitted: _go,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Search products', hintStyle: TextStyle(color: C.s400)),
              ),
            ),
            if (_q.text.isNotEmpty)
              IconButton(visualDensity: VisualDensity.compact, onPressed: () => setState(() {
                    _q.clear();
                    _assist = null;
                    _query = null;
                  }), icon: const Icon(Icons.cancel_rounded, size: 18, color: C.s400)),
            IconButton(visualDensity: VisualDensity.compact, onPressed: () => openPhotoSearch(context), icon: const Icon(Icons.photo_camera_outlined, size: 19, color: C.s600), tooltip: 'Search by photo'),
            Material(
              color: C.brandDark,
              shape: const StadiumBorder(),
              child: InkWell(customBorder: const StadiumBorder(), onTap: () => _go(_q.text), child: const SizedBox(width: 44, height: 32, child: Icon(Icons.search_rounded, size: 19, color: Colors.white))),
            ),
          ]),
        ),
      ),
      body: _query != null ? SearchResults(key: ValueKey(_query), query: _query!) : (_q.text.trim().length >= 2 && _assist != null ? _typing(_assist!) : _idle()),
    );
  }

  /// While typing, in the website's order (SearchAssist): what it understood; the searches it completes, first;
  /// the best category with its kinds; the other categories; the top products; then all the results, or the
  /// offer to source it.
  Widget _typing(Map<String, dynamic> j) {
    final intent = (j['intent'] as Map?) ?? const {};
    final typed = _q.text.trim();
    final corrected = intent['corrected'] as String?;
    final original = intent['original'] as String?;
    final wasCorrected = corrected != null && original != null && corrected.toLowerCase() != original.toLowerCase();
    final budget = (intent['budget'] as Map?)?['label'] as String?;
    final quantity = (intent['quantity'] as Map?)?['label'] as String?;
    final completions = ((j['completions'] as List?) ?? const []).map((e) => '$e').take(7).toList();
    final primary = ((intent['primary'] as List?) ?? const []).map(_Cat.from).toList();
    final listed = ((j['categories'] as List?) ?? const []).map(_Cat.from).toList();
    final products = ((j['products'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null).take(6).toList();
    final best = primary.isEmpty ? null : primary.first;
    final bestNode = best == null || _tree == null ? null : findNode(_tree!, best.id);
    final bestImage = best == null ? null : (listed.where((c) => c.id == best.id).firstOrNull?.image ?? bestNode?.displayThumbnail);
    final kinds = bestNode == null ? const <CategoryNode>[] : bestNode.children.where((k) => k.recursiveProductCount > 0).take(6).toList();
    final also = listed.where((c) => c.id != best?.id).take(4).toList();
    int? countOf(String id) => _tree == null ? null : findNode(_tree!, id)?.recursiveProductCount;

    return ListView(padding: EdgeInsets.fromLTRB(12, 10, 12, 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
      if (wasCorrected || budget != null || quantity != null)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: LinearGradient(colors: [C.brand.withValues(alpha: 0.08), C.brand.withValues(alpha: 0)])),
          child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('We read this as', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.brandDark)),
            _Tag(icon: wasCorrected ? Icons.spellcheck_rounded : null, text: (intent['text'] as String?) ?? typed, bg: Colors.white, fg: C.s800, ring: C.s200),
            if (budget != null) _Tag(icon: Icons.account_balance_wallet_outlined, text: budget, bg: const Color(0xFFFFFBEB), fg: const Color(0xFF92400E), ring: const Color(0xFFFDE68A)),
            if (quantity != null) _Tag(icon: Icons.inventory_2_outlined, text: quantity, bg: const Color(0xFFECFDF5), fg: const Color(0xFF065F46), ring: const Color(0xFFA7F3D0)),
            if (wasCorrected) Text('(you typed "$original")', style: const TextStyle(fontSize: 12.5, color: C.s500)),
            if (budget != null) const SizedBox(width: double.infinity, child: Text('Prices are quoted to order: your budget goes with your request, and we source within it.', style: TextStyle(fontSize: 11.5, color: C.s500))),
          ]),
        ),
      for (final c in completions)
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _go(c),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 11, 2, 11),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 18, color: C.s400),
              const SizedBox(width: 12),
              Expanded(child: _completion(c, typed)),
              InkResponse(
                radius: 20,
                onTap: () {
                  _q.text = '$c ';
                  _q.selection = TextSelection.collapsed(offset: _q.text.length);
                  _suggest(_q.text);
                },
                child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.north_west_rounded, size: 17, color: C.s400)),
              ),
            ]),
          ),
        ),
      if (best != null)
        Container(
          margin: const EdgeInsets.only(top: 6, bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.brand.withValues(alpha: 0.18)),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.brand.withValues(alpha: 0.07), Colors.white, Colors.white]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _openCategory(best.id),
              child: Row(children: [
                SizedBox(width: 56, height: 56, child: NetImg(bestImage, width: 56, radius: 12)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('BEST MATCH', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: C.brandDark)),
                    const SizedBox(height: 2),
                    Text(best.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w800, color: C.s900)),
                    const SizedBox(height: 2),
                    Text(['${_count.format(best.total > 0 ? best.total : (countOf(best.id) ?? 0))} products', if (best.parent != null) 'in ${best.parent}'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.s500)),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: C.brand),
              ]),
            ),
            if (kinds.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final k in kinds)
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => openCategory(context, k),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: C.s200)),
                      child: Text.rich(TextSpan(text: k.name, children: [TextSpan(text: '  ${_count.format(k.recursiveProductCount)}', style: const TextStyle(fontWeight: FontWeight.w500, color: C.s400))]), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.s700)),
                    ),
                  ),
              ]),
            ],
          ]),
        ),
      if (also.isNotEmpty) ...[
        _Head(best != null ? 'Also in' : 'Categories'),
        for (final c in also)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openCategory(c.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: Row(children: [
                SizedBox(width: 36, height: 36, child: NetImg(c.image, width: 36, radius: 10)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(text: c.name, children: [if (c.parent != null) TextSpan(text: '   IN ${c.parent!.toUpperCase()}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: C.s400))]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.s800),
                  ),
                ),
                if (countOf(c.id) != null) Text(_count.format(countOf(c.id)), style: const TextStyle(fontSize: 11.5, color: C.s400)),
              ]),
            ),
          ),
      ],
      if (products.isNotEmpty) ...[
        const Divider(height: 20, color: C.s100),
        const _Head('Top matches'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          childAspectRatio: 2.6,
          crossAxisSpacing: 4,
          children: [
            for (final p in products)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(children: [
                    SizedBox(width: 48, height: 48, child: NetImg(p.imageUrl, width: 48, radius: 10)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.25, fontWeight: FontWeight.w700, color: C.s800)),
                        if (p.category != null) Text(p.category!.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: C.s400)),
                      ]),
                    ),
                  ]),
                ),
              ),
          ],
        ),
      ],
      const Divider(height: 20, color: C.s100),
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _go(typed),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(children: [
            const Icon(Icons.search_rounded, size: 18, color: C.brandDark),
            const SizedBox(width: 10),
            Expanded(child: Text.rich(TextSpan(text: 'See all results for ', children: [TextSpan(text: '"$typed"', style: const TextStyle(fontWeight: FontWeight.w800, color: C.s900))]), style: const TextStyle(fontSize: 14, color: C.s600))),
            const Icon(Icons.keyboard_return_rounded, size: 16, color: C.s400),
          ]),
        ),
      ),
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showQuote(context, lookingFor: typed),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(children: [
            Icon(Icons.handshake_outlined, size: 18, color: C.brandDark),
            SizedBox(width: 10),
            Expanded(child: Text("Not quite it? We'll source it for you", style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.brandDark))),
            Icon(Icons.chevron_right_rounded, size: 18, color: C.brandDark),
          ]),
        ),
      ),
    ]);
  }

  /// A completion as the website draws it: what was typed plain, what it adds in bold.
  Widget _completion(String text, String typed) {
    final words = text.split(' ');
    final typedWords = typed.toLowerCase().split(' ').where((w) => w.isNotEmpty).toList();
    final spans = <TextSpan>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final lw = w.toLowerCase();
      final full = typedWords.contains(lw);
      final prefix = typedWords.where((t) => lw.startsWith(t) && t.length < lw.length).fold<String>('', (a, t) => t.length > a.length ? t : a);
      if (i > 0) spans.add(const TextSpan(text: ' '));
      if (full) {
        spans.add(TextSpan(text: w, style: const TextStyle(color: C.s600)));
      } else if (prefix.isNotEmpty) {
        spans.add(TextSpan(text: w.substring(0, prefix.length), style: const TextStyle(color: C.s600)));
        spans.add(TextSpan(text: w.substring(prefix.length), style: const TextStyle(fontWeight: FontWeight.w700, color: C.s900)));
      } else {
        spans.add(TextSpan(text: w, style: const TextStyle(fontWeight: FontWeight.w700, color: C.s900)));
      }
    }
    return Text.rich(TextSpan(children: spans), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15));
  }

  Widget _idle() {
    return ListView(padding: EdgeInsets.only(bottom: 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openPhotoSearch(context),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [Color(0xFFE8F7FA), Color(0xFFF3FBF9)]), border: Border.all(color: const Color(0x3327A8C4))),
            child: const Row(children: [
              CircleAvatar(radius: 22, backgroundColor: C.brandDark, child: Icon(Icons.photo_camera_outlined, color: Colors.white)),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Search by photo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: C.s900)),
                  SizedBox(height: 2),
                  Text('Snap a product, and we find it in our catalogue.', style: TextStyle(fontSize: 13, color: C.s600)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: C.brandDark),
            ]),
          ),
        ),
      ),
      if (_recent.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 8, 8),
          child: Row(children: [
            const Expanded(child: Text('Recent searches', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: C.s900))),
            TextButton(onPressed: () async {
              (await SharedPreferences.getInstance()).remove('recent_searches');
              setState(() => _recent = []);
            }, child: const Text('Clear')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [for (final r in _recent) ActionChip(label: Text(r), onPressed: () => _go(r), backgroundColor: C.s100, side: BorderSide.none, shape: const StadiumBorder())]),
        ),
      ],
      if (_popular.isNotEmpty) ...[
        const _Head('Popular categories'),
        for (final h in _popular.take(10))
          ListTile(leading: ClipOval(child: SizedBox(width: 38, height: 38, child: NetImg(h.image, width: 38))), title: Text(h.name), trailing: const Icon(Icons.chevron_right_rounded, color: C.s400), onTap: () => _openCategory(h.id)),
      ],
    ]);
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 8), child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: C.s500)));
}

/// A tag in the "We read this as" line.
class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.bg, required this.fg, required this.ring, this.icon});
  final String text;
  final IconData? icon;
  final Color bg, fg, ring;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99), border: Border.all(color: ring)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)], Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg))]),
      );
}


/// The results of a search, as the website's catalogue shows them: what was searched (put right when misspelt),
/// how many, the categories it reaches to narrow by, then the products two across, more as the end nears.
class SearchResults extends StatefulWidget {
  const SearchResults({super.key, required this.query, this.categoryId});
  final String query;
  final String? categoryId;
  @override
  State<SearchResults> createState() => _SearchResultsState();
}

class _SearchResultsState extends State<SearchResults> {
  final _scroll = ScrollController();
  final _products = <Product>[];
  int _page = 0, _total = 0;
  bool _loading = false, _done = false;
  String? _error, _correctedFrom, _shown;
  List<_Cat> _cats = [];
  late String? _cat = widget.categoryId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 900) _next();
    });
    _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      final q = <String, String>{'q': widget.query, 'limit': '40', 'page': '$page'};
      if (_cat != null) q['categoryId'] = _cat!;
      final j = await Api.get('/products/', query: q) as Map<String, dynamic>;
      final got = ((j['data'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null).toList();
      if (!mounted) return;
      final s = j['search'] as Map<String, dynamic>?;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        _total = ((j['pagination'] as Map?)?['total'] as num?)?.toInt() ?? _total;
        if (page == 1 && s != null) {
          _shown = s['text'] as String?;
          _correctedFrom = s['corrected'] == true ? s['typed'] as String? : null;
          if (_cats.isEmpty) _cats = [...((s['primary'] as List?) ?? const []), ...((s['related'] as List?) ?? const [])].map(_Cat.from).take(10).toList();
        }
        if (got.isEmpty || page >= 10) _done = true;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _narrow(String? id) {
    setState(() {
      _cat = id;
      _products.clear();
      _page = 0;
      _done = false;
    });
    _next();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _products.isEmpty) return EmptyState(icon: Icons.wifi_off_rounded, title: 'Search did not finish', text: _error!);
    return CustomScrollView(controller: _scroll, slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_correctedFrom != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('Showing results for "${_shown ?? widget.query}" — you typed "$_correctedFrom"', style: const TextStyle(fontSize: 13, color: C.s600))),
            if (_page > 0) Text(_total > 0 ? '${_count.format(_total)} products' : 'No exact matches', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.s500)),
          ]),
        ),
      ),
      if (_cats.isNotEmpty)
        SliverToBoxAdapter(
          child: SizedBox(
            height: 46,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 6, 16, 4), children: [
              _Chip(label: 'All', on: _cat == null, onTap: () => _narrow(null)),
              for (final c in _cats) _Chip(label: c.name, on: _cat == c.id, onTap: () => _narrow(c.id)),
            ]),
          ),
        ),
      if (_done && _products.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(icon: Icons.search_off_rounded, title: 'Nothing found for "${widget.query}"', text: 'Our catalogue shows what we source, not all of it. Tell us what you need and our team will find it.', action: 'Request this product', onAction: () => showQuote(context, lookingFor: widget.query)),
        )
      else ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
            delegate: SliverChildBuilderDelegate((context, i) {
              if (i >= _products.length) return const CardSkeleton();
              final p = _products[i];
              return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
            }, childCount: _products.isEmpty ? 6 : _products.length),
          ),
        ),
        SliverToBoxAdapter(child: _loading && _products.isNotEmpty ? const LoadingRow() : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom)),
      ],
    ]);
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});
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
          selectedColor: C.brandDark,
          backgroundColor: C.s100,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.white : C.s700),
        ),
      );
}

/// Search by photo, the website's: the camera or a picture, made upright, resized and sent as a labelled JPEG;
/// then what it is, each thing found in it boxed on the photo (tap one to search for it), the categories it
/// belongs to, and the catalogue's matches.
Future<void> openPhotoSearch(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHandle(),
        const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 2), child: Text('Search by photo', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text('A clear photo of one product works best.', style: TextStyle(fontSize: 13.5, color: C.s500))),
        ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFFE8F7FA), child: Icon(Icons.photo_camera_outlined, color: C.brandDark)), title: const Text('Take a photo', style: TextStyle(fontWeight: FontWeight.w600)), onTap: () => Navigator.pop(context, ImageSource.camera)),
        ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFFE8F7FA), child: Icon(Icons.photo_library_outlined, color: C.brandDark)), title: const Text('Choose from your photos', style: TextStyle(fontWeight: FontWeight.w600)), onTap: () => Navigator.pop(context, ImageSource.gallery)),
        const SizedBox(height: 12),
      ]),
    ),
  );
  if (source == null || !context.mounted) return;
  final file = await ImagePicker().pickImage(source: source, maxWidth: 2000, maxHeight: 2000, imageQuality: 90);
  if (file == null || !context.mounted) return;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => PhotoResults(bytes: bytes)));
}

class _Found {
  const _Found(this.label, this.query, this.box);
  final String label, query;

  /// ymin, xmin, ymax, xmax on a 0–1000 scale, as the website draws them.
  final List<double>? box;
}

class PhotoResults extends StatefulWidget {
  const PhotoResults({super.key, required this.bytes});
  final Uint8List bytes;
  @override
  State<PhotoResults> createState() => _PhotoResultsState();
}

class _PhotoResultsState extends State<PhotoResults> {
  Map<String, dynamic>? _answer;
  String? _error;
  bool _slow = false;
  Timer? _slowTimer;
  List<_Found> _found = [];
  int _picked = 0;

  /// The photo's own shape, upright, so the found boxes sit where they were found.
  double _aspect = 4 / 3;

  // One page to scroll, the photo at its top (a list inside a list had locked the way back up: the owner,
  // 2026-10-16). The photo search's own matches first; then the catalogue's, page by page, for what it read.
  final _scroll = ScrollController();
  final _products = <Product>[];
  int _page = 0, _seq = 0;
  bool _loading = false, _done = false;
  String? _cat;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_answer != null && _scroll.position.extentAfter < 900) _next();
    });
    _run();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  String get _what => (_answer?['productType'] as String?) ?? (_answer?['query'] as String?) ?? 'this product';
  String get _query => _found.isNotEmpty ? _found[_picked].query : ((_answer?['searchQuery'] as String?) ?? _what);

  Future<void> _run() async {
    setState(() {
      _error = null;
      _answer = null;
      _slow = false;
    });
    _slowTimer?.cancel();
    // The website's "Still looking" once the answer takes a while.
    _slowTimer = Timer(const Duration(seconds: 8), () => mounted ? setState(() => _slow = true) : null);
    try {
      final jpeg = await Future(() {
        final decoded = img.decodeImage(widget.bytes);
        if (decoded == null) return widget.bytes;
        final upright = img.bakeOrientation(decoded);
        _aspect = upright.width / upright.height;
        final big = upright.width > 1280 || upright.height > 1280;
        final small = big ? img.copyResize(upright, width: upright.width >= upright.height ? 1280 : null, height: upright.height > upright.width ? 1280 : null) : upright;
        return Uint8List.fromList(img.encodeJpg(small, quality: 82));
      });
      final j = await Api.upload('/search/image/', jpeg) as Map<String, dynamic>;
      if (!mounted) return;
      final items = ((j['items'] as List?) ?? const []).map((e) {
        final m = e as Map;
        final b = m['box'];
        return _Found('${m['label']}', '${m['query'] ?? m['label']}', b is List && b.length == 4 ? b.map((v) => (v as num).toDouble()).toList() : null);
      }).toList();
      setState(() {
        _answer = j;
        _found = items;
        _picked = 0;
      });
      _restart();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _slowTimer?.cancel();
    }
  }

  /// The list over again for what is picked: the photo's own matches when it is the photo's first thing and no
  /// category narrows it; then, or otherwise, the catalogue's for the words.
  void _restart() {
    _seq++;
    _products.clear();
    _page = 0;
    _done = false;
    _loading = false;
    if (_picked == 0 && _cat == null) {
      final own = ((_answer?['products'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null);
      _products.addAll(own);
    }
    setState(() {});
    _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    final mine = _seq;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      final got = await Catalogue.products(query: _query, categoryId: _cat, page: page);
      if (mine != _seq || !mounted) return;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 10) _done = true;
      });
    } catch (_) {
      if (mine == _seq && mounted) setState(() => _done = true);
    } finally {
      if (mine == _seq && mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final j = _answer;
    return Scaffold(
      appBar: pageBar('Photo search'),
      body: _error != null
          ? EmptyState(icon: Icons.image_not_supported_outlined, title: 'Could not search with that photo', text: _error!, action: 'Try again', onAction: _run)
          : j == null
              ? _waiting()
              : j['isProduct'] == false
                  ? EmptyState(icon: Icons.help_outline_rounded, title: 'We could not see a product', text: (j['message'] as String?) ?? 'Try a closer photo of the product on its own.', action: 'Try another photo', onAction: () => Navigator.pop(context))
                  : _results(j),
    );
  }

  Widget _waiting() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(alignment: Alignment.center, children: [
            ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.memory(widget.bytes, width: 180, height: 180, fit: BoxFit.cover)),
            Container(width: 180, height: 180, decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: Colors.black.withValues(alpha: 0.18))),
            const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white)),
          ]),
          const SizedBox(height: 18),
          Text(_slow ? 'Still looking…' : 'Looking for products like this…', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: C.s700)),
          const SizedBox(height: 4),
          const Text('We read the photo and search the catalogue.', style: TextStyle(fontSize: 13, color: C.s500)),
        ]),
      );

  Widget _results(Map<String, dynamic> j) {
    final cats = ((j['categories'] as List?) ?? const []).map(_Cat.from).take(8).toList();
    return CustomScrollView(controller: _scroll, slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              final aspect = _aspect.clamp(0.6, 1.8);
              return ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: aspect,
                  child: Stack(fit: StackFit.expand, children: [
                    Image.memory(widget.bytes, fit: BoxFit.fill),
                    for (var i = 0; i < _found.length; i++)
                      if (_found[i].box != null) _boxFor(i, w, w / aspect),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 12),
            Text.rich(TextSpan(text: 'We think this is ', style: const TextStyle(color: C.s600), children: [TextSpan(text: _what, style: const TextStyle(fontWeight: FontWeight.w800, color: C.s900))]), style: const TextStyle(fontSize: 15)),
            if (_found.length > 1) ...[
              const SizedBox(height: 10),
              const Text('Found in your photo — tap one to search for it', style: TextStyle(fontSize: 12.5, color: C.s500)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (var i = 0; i < _found.length; i++)
                  _Chip(label: _found[i].label, on: i == _picked, onTap: () {
                    if (_picked == i) return;
                    _picked = i;
                    _cat = null;
                    _restart();
                  }),
              ]),
            ],
            if (cats.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  _Chip(label: 'All', on: _cat == null, onTap: () {
                    if (_cat == null) return;
                    _cat = null;
                    _restart();
                  }),
                  for (final c in cats)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: c.best ? const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF59E0B)) : null,
                        label: Text(c.total > 0 ? '${c.name} · ${_count.format(c.total)}' : c.name),
                        selected: _cat == c.id,
                        onSelected: (_) {
                          if (_cat == c.id) return;
                          _cat = c.id;
                          _restart();
                        },
                        showCheckmark: false,
                        selectedColor: C.brandDark,
                        backgroundColor: C.s100,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: _cat == c.id ? Colors.white : C.s700),
                      ),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 12),
          ]),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
          delegate: SliverChildBuilderDelegate((context, i) {
            if (i >= _products.length) return const CardSkeleton();
            final p = _products[i];
            return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
          }, childCount: _products.isEmpty && !_done ? 6 : _products.length),
        ),
      ),
      SliverToBoxAdapter(
        child: _done && _products.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  const Text('No close matches in the catalogue', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.s800)),
                  const SizedBox(height: 10),
                  PrimaryButton(label: 'Ask us to source it', onPressed: () => showQuote(context, lookingFor: _what)),
                ]),
              )
            : _loading && _products.isNotEmpty
                ? const LoadingRow()
                : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom),
      ),
    ]);
  }

  Widget _boxFor(int i, double w, double h) {
    final b = _found[i].box!;
    final on = i == _picked;
    return Positioned(
      left: b[1] / 1000 * w,
      top: b[0] / 1000 * h,
      width: (b[3] - b[1]) / 1000 * w,
      height: (b[2] - b[0]) / 1000 * h,
      child: GestureDetector(
        onTap: () {
          if (_picked == i) return;
          _picked = i;
          _cat = null;
          _restart();
        },
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: on ? C.brand : Colors.white.withValues(alpha: 0.75), width: on ? 3 : 1.5), borderRadius: BorderRadius.circular(10)),
          alignment: Alignment.topLeft,
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: on ? C.brand : Colors.black54, borderRadius: BorderRadius.circular(99)),
            child: Text(_found[i].label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}
