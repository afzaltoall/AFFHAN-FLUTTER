import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/no_internet.dart';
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
  Map<String, CategoryNode> _index = {};
  String? _query;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _recent = p.getStringList('recent_searches') ?? []);
    });
    Catalogue.hints().then((h) => mounted ? setState(() => _popular = h) : null);
    Catalogue.tree().then((t) {
      if (!mounted) return;
      setState(() {
        _tree = t;
        _index = indexTree(t);
      });
    });
    if (widget.initial.isNotEmpty) _suggest(widget.initial);
  }

  void _suggest(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (v.trim().isEmpty) return setState(() => _assist = null);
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
                onTapOutside: closeKeyboard,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Search products', hintStyle: TextStyle(color: C.s400)),
              ),
            ),
            // Cleared to type again: part of the field, so the keyboard stays.
            if (_q.text.isNotEmpty)
              TextFieldTapRegion(
                child: IconButton(tooltip: 'Clear', visualDensity: VisualDensity.compact, onPressed: () => setState(() {
                      _q.clear();
                      _assist = null;
                      _query = null;
                    }), icon: const Icon(Icons.cancel_rounded, size: 18, color: C.s400)),
              ),
            IconButton(visualDensity: VisualDensity.compact, onPressed: () => openPhotoSearch(context), icon: const Icon(Icons.photo_camera_outlined, size: 19, color: C.s600), tooltip: 'Search by photo'),
            Material(
              color: C.brandDark,
              shape: const StadiumBorder(),
              child: InkWell(customBorder: const StadiumBorder(), onTap: () => _go(_q.text), child: const SizedBox(width: 44, height: 32, child: Icon(Icons.search_rounded, size: 19, color: Colors.white))),
            ),
          ]),
        ),
      ),
      body: _query != null
          ? SearchResults(key: ValueKey(_query), query: _query!)
          : _q.text.trim().isEmpty
              ? _idle()
              : _assist != null
                  ? _typing(_assist!)
                  : _instant(),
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
    final understood = ((intent['text'] as String?) ?? '').trim().isNotEmpty;
    final best = !understood || primary.isEmpty ? null : primary.first;
    final bestNode = best == null || _tree == null ? null : findNode(_tree!, best.id);
    final bestImage = best == null ? null : (listed.where((c) => c.id == best.id).firstOrNull?.image ?? bestNode?.displayThumbnail);
    final kinds = bestNode == null ? const <CategoryNode>[] : bestNode.children.where((k) => k.recursiveProductCount > 0).take(6).toList();
    final also = understood ? listed.where((c) => c.id != best?.id).take(4).toList() : const <_Cat>[];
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
              // Into the box to go on typing: part of the field, so the keyboard stays.
              TextFieldTapRegion(
                child: InkResponse(
                  radius: 20,
                  onTap: () {
                    _q.text = '$c ';
                    _q.selection = TextSelection.collapsed(offset: _q.text.length);
                    _suggest(_q.text);
                  },
                  child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.north_west_rounded, size: 17, color: C.s400)),
                ),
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
                    const Text('Best match', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.brandDark)),
                    const SizedBox(height: 2),
                    Text(best.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: C.s900)),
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
      if (!understood) ..._startingSo(typed),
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
                    TextSpan(text: c.name, children: [if (c.parent != null) TextSpan(text: '  in ${c.parent!}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Color(0xFF999999)))]),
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
                        if (p.category != null) Text(p.category!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Color(0xFF999999))),
                      ]),
                    ),
                  ]),
                ),
              ),
          ],
        ),
      ],
      const Divider(height: 20, color: C.s100),
      ..._foot(typed),
    ]);
  }

  /// See all results, and the offer to source what is not listed.
  List<Widget> _foot(String typed) => [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _go(typed),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 18, color: C.brandDark),
              const SizedBox(width: 10),
              Expanded(child: Text.rich(TextSpan(text: 'See all results for ', children: [TextSpan(text: '"$typed"', style: const TextStyle(fontWeight: FontWeight.w700, color: C.s900))]), style: const TextStyle(fontSize: 14, color: C.s600))),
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
      ];

  /// The first keystroke's answer while the website's is on its way: the searches already made that have it, and
  /// the categories that start so, from what the app holds, so a letter never shows the page as it was before
  /// typing (the owner, 2026-10-16).
  Widget _instant() {
    final typed = _q.text.trim();
    final t = typed.toLowerCase();
    final recent = _recent.where((r) => r.toLowerCase().contains(t)).take(3).toList();
    return ListView(padding: EdgeInsets.fromLTRB(12, 10, 12, 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
      for (final r in recent)
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _go(r),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 11, 10, 11),
            child: Row(children: [
              const Icon(Icons.history_rounded, size: 18, color: C.s400),
              const SizedBox(width: 12),
              Expanded(child: _completion(r, typed)),
            ]),
          ),
        ),
      ..._startingSo(typed),
      const Divider(height: 20, color: C.s100),
      ..._foot(typed),
    ]);
  }

  /// The categories with a word that starts as typed (or holding the words, when there are several), the biggest
  /// first, as the catalogue's own names: a shortcut while the search has read no word yet.
  List<Widget> _startingSo(String typed) {
    final t = typed.toLowerCase();
    if (t.isEmpty || _index.isEmpty) return const [];
    bool starts(String name) {
      final n = name.toLowerCase().replaceAll("'s", '');
      return t.contains(' ') ? n.contains(t) : n.split(RegExp(r'[^a-z0-9]+')).any((w) => w.startsWith(t));
    }

    final hits = _index.values.where((n) => n.recursiveProductCount > 0 && starts(n.name)).toList()
      ..sort((a, b) => b.recursiveProductCount.compareTo(a.recursiveProductCount));
    if (hits.isEmpty) return const [];
    return [
      const _Head('Categories'),
      for (final n in hits.take(5))
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openCategory(context, n),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(children: [
              SizedBox(width: 36, height: 36, child: NetImg(n.displayThumbnail, width: 36, radius: 10)),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(text: categoryLabel(n.name, _index[n.parentId]?.name), children: [
                    if (_index[n.parentId] != null) TextSpan(text: '  in ${_index[n.parentId]!.name}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Color(0xFF999999))),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.s800),
                ),
              ),
              Text(_count.format(n.recursiveProductCount), style: const TextStyle(fontSize: 11.5, color: C.s400)),
            ]),
          ),
        ),
    ];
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

  /// Before anything is typed, as Alibaba's search: the last searches, then the popular categories. Search by photo is
  /// the camera in the bar above, where Alibaba and the website keep it (a card here, a tinted box with a promise
  /// under it, read as generated: the owner, 2026-11-17).
  Widget _idle() {
    return ListView(padding: EdgeInsets.only(bottom: 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
      if (_recent.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
          child: Row(children: [
            const Expanded(child: Text('Recent searches', style: _sectionTitle)),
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
          ListTile(
            leading: ClipOval(child: SizedBox(width: 38, height: 38, child: NetImg(h.image, width: 38))),
            title: Text(h.name, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, color: C.meInk)),
            trailing: const Icon(Icons.chevron_right_rounded, color: C.s400),
            onTap: () => _openCategory(h.id),
          ),
      ],
    ]);
  }
}

/// A section's title on the search page, as the app's other section titles (16, bold, the app's ink): never the small
/// grey spaced label it was, which read as generated beside "Recent searches" in a style of its own.
const _sectionTitle = TextStyle(fontFamily: kMeFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.meInk);

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 8), child: Text(text, style: _sectionTitle));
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
    Offline.back.addListener(_cameBack);
    _next();
  }

  @override
  void dispose() {
    Offline.back.removeListener(_cameBack);
    _scroll.dispose();
    super.dispose();
  }

  /// The connection is back (core/offline.dart): a search that could not finish finishes now, by itself.
  void _cameBack() {
    if (mounted && _error != null) _retry();
  }

  void _retry() {
    setState(() => _error = null);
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
    if (_error != null && _products.isEmpty) {
      return LoadFailed(onRetry: _retry, other: EmptyState(icon: Icons.wifi_off_rounded, title: 'Search did not finish', text: _error!, action: 'Try again', onAction: _retry));
    }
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
        const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 2), child: Text('Search by photo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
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

  double get area => box == null ? 0 : (box![2] - box![0]) * (box![3] - box![1]);
}

/// What the catalogue holds for one thing in the photo, as the website's photo results show it (View in
/// ImageSearchButton.tsx): the words searched, the first products, the categories to go on to, how many.
class _View {
  const _View({required this.query, required this.products, required this.categories, required this.total, this.capped = false, this.loose = false});
  final String query;
  final List<Product> products;
  final List<_Cat> categories;
  final int total;
  final bool capped, loose;

  /// The website's `strong`: it names a category, or finds plenty with every word.
  bool get strong => !loose && (categories.any((c) => c.best) || total >= 24);
}

/// The website's fetchView: the catalogue's search for the words, as its results page reads it, with the
/// categories to go on to (the best match first; a category holding a hundredth of the largest share, or one
/// product, is a coincidence, not a branch to offer).
Future<_View> _fetchView(String query) async {
  final j = await Api.get('/products/', query: {'q': query, 'limit': '24', 'page': '1', 'sortBy': 'relevance', 'getChips': 'true'}) as Map<String, dynamic>;
  final facets = ((j['facets'] as List?) ?? const []).cast<Map>();
  final most = facets.fold<int>(0, (m, f) => math.max(m, (f['count'] as num?)?.toInt() ?? 0));
  final floor = math.max(2.0, 0.01 * most);
  final search = j['search'] is Map ? j['search'] as Map : const {};
  final seen = <String>{};
  final cats = <_Cat>[];
  for (final h in ((search['primary'] as List?) ?? const []).cast<Map>()) {
    final path = h['path'];
    final c = _Cat('${h['id']}', '${h['label'] ?? h['name']}'.trim(), parent: path is List && path.isNotEmpty ? '${path.last}' : null, total: (h['total'] as num?)?.toInt() ?? 0, best: true);
    if (seen.add(c.id)) cats.add(c);
  }
  for (final f in facets) {
    final n = (f['count'] as num?)?.toInt() ?? 0;
    if (n < floor) continue;
    final c = _Cat('${f['id']}', '${f['label'] ?? f['name']}'.trim(), parent: (f['parentName'] as String?)?.trim(), total: n);
    if (seen.add(c.id)) cats.add(c);
  }
  final pagination = j['pagination'] is Map ? j['pagination'] as Map : const {};
  final products = ((j['data'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null).toList();
  return _View(
    query: query,
    products: products,
    categories: cats.take(6).toList(),
    total: (pagination['total'] as num?)?.toInt() ?? products.length,
    capped: pagination['totalCapped'] == true,
    loose: search['loose'] == true,
  );
}

/// The website's fetchItemView: a thing's full words ("cream leather office chair") and its plain name ("office
/// chair"), the first worth showing; one of the two not answering leaves the other's.
Future<_View> _fetchItemView(_Found item) async {
  final ladder = {item.query, item.label}.map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty).toList();
  final settled = await Future.wait(ladder.map((q) => _fetchView(q).then<_View?>((v) => v, onError: (Object _) => null)));
  final found = settled.whereType<_View>().toList();
  if (found.isEmpty) throw ApiException(0, 'The catalogue did not answer just now.');
  final firm = found.where((v) => !v.loose).toList()..sort((a, b) => b.total.compareTo(a.total));
  return found.where((v) => v.strong).firstOrNull ?? firm.firstOrNull ?? found.first;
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

  // Each thing's own search, read once (the photo's first thing comes in the answer itself) and the rest read
  // ahead, so picking one shows its products and its own categories at once. They had all shared the first
  // thing's categories: a laptop's "Computer & Office" kept for a smartphone found one data cable (the owner,
  // 2026-10-16).
  final _views = <int, Future<_View>>{};
  _View? _view;
  bool _viewLoading = false, _viewFailed = false;
  int _viewSeq = 0;

  // One page to scroll, the photo at its top (a list inside a list had locked the way back up: the owner,
  // 2026-10-16); more of the picked thing's products as the end comes near.
  final _scroll = ScrollController();
  final _products = <Product>[];
  int _page = 1;
  bool _loading = false, _done = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_view != null && _scroll.position.extentAfter < 900) _next();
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
      // The first thing's search is the answer's own.
      final first = _View(
        query: (j['searchQuery'] as String?) ?? (j['query'] as String?) ?? _what,
        products: ((j['products'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null).toList(),
        categories: ((j['categories'] as List?) ?? const []).map(_Cat.from).take(6).toList(),
        total: (j['total'] as num?)?.toInt() ?? 0,
        capped: j['capped'] == true,
        loose: j['loose'] == true,
      );
      _views
        ..clear()
        ..[0] = Future.value(first);
      for (var i = 1; i < items.length; i++) {
        _views[i] = _fetchItemView(items[i]);
        _views[i]!.ignore();
      }
      setState(() {
        _answer = j;
        _found = items;
        _picked = 0;
      });
      _adopt(first);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _slowTimer?.cancel();
    }
  }

  void _adopt(_View v) {
    setState(() {
      _view = v;
      _viewLoading = false;
      _viewFailed = false;
      _products
        ..clear()
        ..addAll(v.products);
      _page = 1;
      _loading = false;
      _done = v.products.length < 20 || v.total <= v.products.length;
    });
    if (_scroll.hasClients && _scroll.position.extentAfter < 900) _next();
  }

  Future<void> _pick(int i) async {
    if (i == _picked && !_viewFailed) return;
    final mine = ++_viewSeq;
    setState(() {
      _picked = i;
      _viewLoading = true;
      _viewFailed = false;
    });
    try {
      final v = await (_views[i] ??= _fetchItemView(_found[i]));
      if (mine == _viewSeq && mounted) _adopt(v);
    } catch (_) {
      _views.remove(i);
      if (mine == _viewSeq && mounted) {
        setState(() {
          _viewLoading = false;
          _viewFailed = true;
        });
      }
    }
  }

  Future<void> _next() async {
    final v = _view;
    if (v == null || _loading || _done || _viewLoading) return;
    final mine = _viewSeq;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      final got = await Catalogue.products(query: v.query, page: page, limit: 24);
      if (mine != _viewSeq || !mounted) return;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 10) _done = true;
      });
    } catch (_) {
      if (mine == _viewSeq && mounted) setState(() => _done = true);
    } finally {
      if (mine == _viewSeq && mounted) setState(() => _loading = false);
    }
  }

  /// A category chip opens the category, as the website's do.
  Future<void> _openCat(_Cat c) async {
    final node = findNode(await Catalogue.tree(), c.id);
    if (!mounted) return;
    if (node != null) {
      openCategory(context, node);
    } else {
      openSearch(context, c.name);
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
                  : _results(),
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

  String _countLine(_View v) => v.loose
      ? 'Close matches: nothing listed has every word'
      : v.total > 0
          ? '${v.capped ? '${_count.format(v.total)}+' : _count.format(v.total)} ${v.total == 1 ? 'product' : 'products'} like this'
          : 'Nothing listed like this yet';

  Widget _results() {
    final v = _view;
    return CustomScrollView(controller: _scroll, slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _stage(),
            const SizedBox(height: 12),
            Text.rich(TextSpan(text: 'We think this is ', style: const TextStyle(color: C.s600), children: [TextSpan(text: _what, style: const TextStyle(fontWeight: FontWeight.w700, color: C.s900))]), style: const TextStyle(fontSize: 15)),
            if (_found.length > 1) ...[
              const SizedBox(height: 10),
              const Text('Found in your photo — tap one to search for it', style: TextStyle(fontSize: 12.5, color: C.s500)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (var i = 0; i < _found.length; i++) _Chip(label: _found[i].label, on: i == _picked, onTap: () => _pick(i)),
              ]),
            ],
            if (v != null && !_viewFailed) ...[
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text(_countLine(v), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.s800))),
                if (_viewLoading) ...[
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: C.brandDark)),
                  const SizedBox(width: 6),
                  const Text('Searching…', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.brandDark)),
                ],
              ]),
              if (v.categories.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final c in v.categories) _CatChip(cat: c, onTap: () => _openCat(c))]),
              ],
            ],
            const SizedBox(height: 14),
          ]),
        ),
      ),
      if (_viewFailed)
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
            decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.s200)),
            child: Column(children: [
              const Text('These products didn’t load', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: C.s800)),
              const SizedBox(height: 4),
              const Text('The catalogue didn’t answer just now. Your photo is still here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.s600)),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: () => _pick(_picked), icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('Try again')),
            ]),
          ),
        )
      else ...[
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverOpacity(
            opacity: _viewLoading ? 0.45 : 1,
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
              delegate: SliverChildBuilderDelegate((context, i) {
                if (i >= _products.length) return const CardSkeleton();
                final p = _products[i];
                return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
              }, childCount: v == null ? 6 : _products.length),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: v != null && !_viewLoading && _products.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    const Text('No close matches in the catalogue', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.s800)),
                    const SizedBox(height: 10),
                    PrimaryButton(label: 'Ask us to source it', onPressed: () => showQuote(context, lookingFor: _found.isEmpty ? _what : _found[_picked].label)),
                  ]),
                )
              : _loading && _products.isNotEmpty
                  ? const LoadingRow()
                  : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom),
        ),
      ],
    ]);
  }

  /// The photo, as the website's stage: no taller than a little over a third of the screen, so its products show
  /// under it; each thing found outlined where it is, the one searched lit and the rest dimmed, every label on one
  /// line where no other is (_placeTags). Bigger boxes sit under smaller ones, so a press lands on the smallest.
  Widget _stage() {
    return LayoutBuilder(builder: (context, c) {
      final maxH = MediaQuery.sizeOf(context).height * 0.42;
      var w = c.maxWidth, h = c.maxWidth / _aspect;
      if (h > maxH) {
        h = maxH;
        w = h * _aspect;
      }
      final boxed = [for (var i = 0; i < _found.length; i++) if (_found[i].box != null) i];
      final lit = _found.isEmpty ? null : _found[_picked].box;
      final spots = _placeTags(w, h);
      final order = [...boxed]..sort((a, b) => _found[b].area.compareTo(_found[a].area));
      Rect rectOf(List<double> b) => Rect.fromLTRB(b[1] / 1000 * w, b[0] / 1000 * h, b[3] / 1000 * w, b[2] / 1000 * h);
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(children: [
              Positioned.fill(child: Image.memory(widget.bytes, fit: BoxFit.fill)),
              if (lit != null && boxed.length > 1) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Dim(rectOf(lit))))),
              for (final i in order)
                Positioned.fromRect(
                  rect: rectOf(_found[i].box!),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _pick(i),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: i == _picked ? C.brand : Colors.white.withValues(alpha: 0.8), width: i == _picked ? 3 : 1.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              for (final i in boxed)
                if (spots[i] != null)
                  Positioned(
                    left: spots[i]!.dx,
                    top: spots[i]!.dy,
                    child: GestureDetector(
                      onTap: () => _pick(i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: i == _picked ? C.brand : Colors.black.withValues(alpha: 0.62), borderRadius: BorderRadius.circular(99)),
                        child: Text(_found[i].label, maxLines: 1, softWrap: false, style: _tagStyle),
                      ),
                    ),
                  ),
            ]),
          ),
        ),
      );
    });
  }

  static const _tagStyle = TextStyle(color: Colors.white, fontSize: 11, height: 1.3, fontWeight: FontWeight.w700);

  /// Each label's spot on the stage (placePhotoTags), measured at the reader's text size.
  List<Offset?> _placeTags(double W, double H) {
    final scaler = MediaQuery.textScalerOf(context);
    final sizes = [
      for (final f in _found)
        () {
          final tp = TextPainter(text: TextSpan(text: f.label, style: _tagStyle), textDirection: TextDirection.ltr, maxLines: 1, textScaler: scaler)..layout();
          return Size(tp.width + 14, tp.height + 4);
        }(),
    ];
    return placePhotoTags(sizes, [for (final f in _found) f.box], W, H, _picked);
  }
}

/// The website's placeTags (ImageSearchButton.tsx): each label at the first of six spots by its box (inside its top
/// corner, over it, inside its foot, under it, then the right-hand corners) that no label placed before it
/// overlaps; the smallest box placed first, so the tightest gets its own corner and labels stay put as the choice
/// moves. Short of room for every label apart, the chosen one's goes first and any that would cover another is left
/// off (null): its thing is still boxed, and in the chips. Boxes are ymin, xmin, ymax, xmax on 0-1000.
List<Offset?> placePhotoTags(List<Size> sizes, List<List<double>?> boxes, double W, double H, int active) {
  double area(List<double>? b) => b == null ? 0 : (b[2] - b[0]) * (b[3] - b[1]);
  (List<Offset?>, int) run(List<int> order, bool strict) {
    final spots = List<Offset?>.filled(boxes.length, null);
    final placed = <Rect>[];
    var clashes = 0;
    for (final i in order) {
      final b = boxes[i];
      if (b == null) continue;
      final w = sizes[i].width, h = sizes[i].height;
      final top = b[0] / 1000 * H, left = b[1] / 1000 * W, bottom = b[2] / 1000 * H, right = b[3] / 1000 * W;
      Offset fit(double x, double y) => Offset(x.clamp(4, math.max(4, W - w - 4)).toDouble(), y.clamp(4, math.max(4, H - h - 4)).toDouble());
      final tries = [fit(left + 6, top + 6), fit(left, top - h - 5), fit(left + 6, bottom - h - 6), fit(left, bottom + 5), fit(right - w - 6, top + 6), fit(right - w - 6, bottom - h - 6)];
      double clash(Offset c) => placed.fold(0.0, (sum, r) {
            final ox = math.max(0.0, math.min(c.dx + w + 3, r.right) - math.max(c.dx - 3, r.left));
            final oy = math.max(0.0, math.min(c.dy + h + 3, r.bottom) - math.max(c.dy - 3, r.top));
            return sum + ox * oy;
          });
      var best = tries.first;
      var least = double.infinity;
      for (final c in tries) {
        final o = clash(c);
        if (o < least) {
          best = c;
          least = o;
        }
        if (o == 0) break;
      }
      if (least > 0) {
        clashes++;
        if (strict && i != active) continue;
      }
      placed.add(Rect.fromLTWH(best.dx, best.dy, w, h));
      spots[i] = best;
    }
    return (spots, clashes);
  }

  final bySize = [for (var i = 0; i < boxes.length; i++) i]..sort((a, b) => area(boxes[a]).compareTo(area(boxes[b])));
  final steady = run(bySize, false);
  if (steady.$2 == 0) return steady.$1;
  return run([active, ...bySize.where((i) => i != active)], true).$1;
}

/// The photo dimmed but for the thing searched.
class _Dim extends CustomPainter {
  _Dim(this.lit);
  final Rect lit;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(lit, const Radius.circular(10)));
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.32));
  }

  @override
  bool shouldRepaint(_Dim old) => old.lit != lit;
}

/// A category to go on to, as the website's: the best match marked so, its name and how many it holds.
class _CatChip extends StatelessWidget {
  const _CatChip({required this.cat, required this.onTap});
  final _Cat cat;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final best = cat.best;
    return Material(
      color: best ? C.brand.withValues(alpha: 0.08) : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: best ? C.brand.withValues(alpha: 0.5) : C.s200)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text.rich(
            TextSpan(children: [
              if (best) const TextSpan(text: 'BEST MATCH  ', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: C.brandDark)),
              TextSpan(text: cat.name),
              if (cat.total > 0) TextSpan(text: '  ${_count.format(cat.total)}', style: const TextStyle(fontWeight: FontWeight.w500, color: C.s400)),
            ]),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: best ? C.brandDeep : C.s700),
          ),
        ),
      ),
    );
  }
}
