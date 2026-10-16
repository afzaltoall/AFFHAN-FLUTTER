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
  String? _query;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _recent = p.getStringList('recent_searches') ?? []);
    });
    Catalogue.hints().then((h) => mounted ? setState(() => _popular = h) : null);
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

  /// What the engine understood, and what it would show, while typing.
  Widget _typing(Map<String, dynamic> j) {
    final intent = (j['intent'] as Map?) ?? const {};
    final corrected = intent['corrected'] as String?;
    final original = intent['original'] as String?;
    final budget = (intent['budget'] as Map?)?['label'] as String?;
    final quantity = intent['quantity'];
    final products = ((j['products'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null).take(8).toList();
    final cats = ((j['categories'] as List?) ?? const []).map(_Cat.from).take(5).toList();
    final completions = ((j['completions'] as List?) ?? const []).map((e) => '$e').take(8).toList();
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      if (corrected != null && original != null && corrected.toLowerCase() != original.toLowerCase())
        InkWell(
          onTap: () => _go(corrected),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text.rich(TextSpan(text: 'Did you mean ', style: const TextStyle(color: C.s600), children: [TextSpan(text: corrected, style: const TextStyle(fontWeight: FontWeight.w800, color: C.brandDark, decoration: TextDecoration.underline)), const TextSpan(text: '?')]), style: const TextStyle(fontSize: 15)),
          ),
        ),
      if (budget != null || quantity != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Wrap(spacing: 8, children: [
            if (budget != null) _Pill(icon: Icons.sell_outlined, text: budget),
            if (quantity is Map && quantity['label'] is String) _Pill(icon: Icons.inventory_2_outlined, text: quantity['label'] as String),
          ]),
        ),
      if (products.isNotEmpty) ...[
        const _Head('Products'),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: products.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => SizedBox(
              width: 104,
              child: PlainProductCard(product: products[i], width: 104, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: products[i])))),
            ),
          ),
        ),
      ],
      if (cats.isNotEmpty) ...[
        const _Head('Categories'),
        for (final c in cats)
          ListTile(
            leading: ClipOval(child: SizedBox(width: 38, height: 38, child: NetImg(c.image, width: 38))),
            title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: c.parent == null ? null : Text('in ${c.parent}', style: const TextStyle(fontSize: 12.5)),
            trailing: const Icon(Icons.chevron_right_rounded, color: C.s400),
            onTap: () => _openCategory(c.id),
          ),
      ],
      if (completions.isNotEmpty) ...[
        const _Head('Searches'),
        for (final c in completions)
          ListTile(
            leading: const Icon(Icons.search_rounded, color: C.s400, size: 20),
            title: _highlight(c, _q.text.trim()),
            trailing: IconButton(icon: const Icon(Icons.north_west_rounded, size: 18, color: C.s400), onPressed: () {
              _q.text = '$c ';
              _q.selection = TextSelection.collapsed(offset: _q.text.length);
              _suggest(_q.text);
            }),
            onTap: () => _go(c),
          ),
      ],
      ListTile(leading: const Icon(Icons.manage_search_rounded, color: C.brandDark), title: Text('Search for "${_q.text.trim()}"', style: const TextStyle(fontWeight: FontWeight.w700, color: C.brandDark)), onTap: () => _go(_q.text)),
    ]);
  }

  Widget _highlight(String text, String typed) {
    final i = text.toLowerCase().indexOf(typed.toLowerCase());
    if (typed.isEmpty || i < 0) return Text(text, style: const TextStyle(fontSize: 15));
    return Text.rich(TextSpan(style: const TextStyle(fontSize: 15, color: C.s500), children: [
      TextSpan(text: text.substring(0, i)),
      TextSpan(text: text.substring(i, i + typed.length), style: const TextStyle(color: C.s900, fontWeight: FontWeight.w700)),
      TextSpan(text: text.substring(i + typed.length)),
    ]));
  }

  Widget _idle() {
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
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

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: const Color(0xFF047857)), const SizedBox(width: 5), Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF047857)))]),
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
        SliverToBoxAdapter(child: _loading && _products.isNotEmpty ? const LoadingRow() : const SizedBox(height: 24)),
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

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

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
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _slowTimer?.cancel();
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
    final what = (j['productType'] as String?) ?? (j['query'] as String?) ?? 'this product';
    final cats = ((j['categories'] as List?) ?? const []).map(_Cat.from).toList();
    final query = _found.isNotEmpty ? _found[_picked].query : ((j['searchQuery'] as String?) ?? what);
    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: _aspect.clamp(0.6, 1.8),
                    child: Stack(fit: StackFit.expand, children: [
                      Image.memory(widget.bytes, fit: BoxFit.fill),
                      for (var i = 0; i < _found.length; i++)
                        if (_found[i].box != null) _boxFor(i, w, w / _aspect.clamp(0.6, 1.8)),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 12),
              Text.rich(TextSpan(text: 'We think this is ', style: const TextStyle(color: C.s600), children: [TextSpan(text: what, style: const TextStyle(fontWeight: FontWeight.w800, color: C.s900))]), style: const TextStyle(fontSize: 15)),
              if (_found.length > 1) ...[
                const SizedBox(height: 10),
                const Text('Found in your photo — tap one to search for it', style: TextStyle(fontSize: 12.5, color: C.s500)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  for (var i = 0; i < _found.length; i++) _Chip(label: _found[i].label, on: i == _picked, onTap: () => setState(() => _picked = i)),
                ]),
              ],
              if (cats.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final c in cats.take(8))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: c.best ? const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF59E0B)) : null,
                          label: Text('${c.name} · ${_count.format(c.total)}'),
                          onPressed: () async {
                            final node = findNode(await Catalogue.tree(), c.id);
                            if (node != null && context.mounted) openCategory(context, node);
                          },
                          backgroundColor: C.s100,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: C.s700),
                        ),
                      ),
                  ]),
                ),
              ],
              const SizedBox(height: 4),
            ]),
          ),
        ),
      ],
      body: SearchResults(key: ValueKey(query), query: query),
    );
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
        onTap: () => setState(() => _picked = i),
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
