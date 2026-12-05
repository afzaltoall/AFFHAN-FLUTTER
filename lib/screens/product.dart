import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/description.dart';
import '../core/interests.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'quote.dart';
import 'shipping.dart';

/// A product's own page, in Alibaba's way of laying one out: the pictures (each opens full screen); the name; its key
/// attributes and how we source it as plain rows, a grey label and its value; its options; its size chart; a few lines
/// of what the supplier says; the supplier's other pictures in one row; the categories beside its own; the products
/// most like it; Inquire Now at the foot. Plain rows, not badges and boxed claims, and the supplier's description read
/// into its parts, never drawn as written: the owner found both read as no page at all (2026-10-16). No price, ever:
/// AFFHAN quotes.
class ProductScreen extends StatefulWidget {
  const ProductScreen({super.key, required this.product});
  final Product product;
  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  late Product _p = widget.product;
  late ParsedDescription _d = parseDescription(_p.description);
  int _at = 0;

  CategoryNode? _category;
  String? _parent;
  List<CategoryNode> _beside = [];
  List<Product>? _similar;
  bool _started = false;

  // The full details have come (the card that opened the page carries only its name, picture and category).
  bool _detailed = false;

  @override
  void initState() {
    super.initState();
    Offline.back.addListener(_cameBack);
    _details();
    // The customer's own trail (Browsing history), only when signed in.
    if (Session.I.signedIn) Api.post('/web/account/history/', {'productId': widget.product.id}).then((_) => Interests.I.touched()).catchError((_) => null);
    _around();
  }

  @override
  void dispose() {
    Offline.back.removeListener(_cameBack);
    super.dispose();
  }

  void _details() {
    Catalogue.product(widget.product.id).then((p) {
      if (!mounted) return;
      _detailed = true;
      setState(() {
        _p = p;
        _d = parseDescription(p.description);
      });
      _around();
    }).catchError((_) {});
  }

  /// The connection is back (core/offline.dart): the details and the similar products that could not load, load now.
  void _cameBack() {
    if (!mounted) return;
    if (!_detailed) _details();
    if (_similar?.isEmpty ?? false) {
      _started = false;
      _around();
    }
  }

  /// Once its category is known: the category, the ones beside it, and the products most like this one.
  Future<void> _around() async {
    final id = _p.categoryId;
    if (_started || id == null) return;
    _started = true;
    final index = indexTree(await Catalogue.tree());
    final node = index[id];
    final parent = node == null ? null : index[node.parentId];
    if (!mounted) return;
    setState(() {
      _category = node;
      _parent = parent?.name;
      _beside = parent == null ? const [] : parent.children.where((c) => c.id != id && c.recursiveProductCount > 0 && c.displayThumbnail != null).take(10).toList();
    });
    final similar = await similarTo(_p, node == null ? null : categoryLabel(node.name, parent?.name));
    if (mounted) setState(() => _similar = similar);
  }

  void _view(List<String> urls, int at) => Navigator.push(context, PageRouteBuilder(opaque: false, pageBuilder: (_, _, _) => PhotoViewer(urls: urls, initial: at), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)));

  @override
  Widget build(BuildContext context) {
    final pics = _p.gallery;
    final w = MediaQuery.sizeOf(context).width;
    final similar = _similar;
    final category = _category;
    final options = <(String, List<String>)>[];
    final attributes = <(String, String)>[];
    for (final (label, value) in _d.specs) {
      final o = optionsOf(label, value);
      o == null ? attributes.add((label, value)) : options.add((label, o));
    }
    final saysOrigin = _d.specs.any((s) => RegExp(r'origin|place of', caseSensitive: false).hasMatch(s.$1));
    String bare(String u) => u.split('?').first;
    final shown = pics.map(bare).toSet();
    final more = _d.images.where((u) => !shown.contains(bare(u))).toList();
    final chart = _d.sizeChart;
    return Scaffold(
      backgroundColor: C.meBand,
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: w,
          backgroundColor: Colors.white,
          leading: Padding(
            padding: const EdgeInsets.all(6),
            child: Material(color: Colors.white.withValues(alpha: 0.92), shape: const CircleBorder(), child: const BackButton()),
          ),
          actions: [Padding(padding: const EdgeInsets.only(right: 10), child: HeartButton(productId: _p.id, size: 40))],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(children: [
              PageView.builder(
                itemCount: pics.isEmpty ? 1 : pics.length,
                onPageChanged: (i) => setState(() => _at = i),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: pics.isEmpty ? null : () => _view(pics, i),
                  child: Container(color: C.tile, child: NetImg(pics.isEmpty ? null : pics[i], width: w, fit: BoxFit.contain, blend: true)),
                ),
              ),
              if (pics.length > 1)
                Positioned(
                  bottom: 14,
                  right: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(99)),
                    child: Text('${_at + 1}/${pics.length}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Section(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Text(_p.name, style: const TextStyle(fontFamily: kMeFont, fontSize: 17, height: 1.4, fontWeight: FontWeight.w600, color: Color(0xFF222222))),
            ),
            _Section(
              title: 'Key attributes',
              child: Column(children: [
                _Row(
                  label: 'Category',
                  value: category == null ? _p.chip : categoryLabel(category.name, _parent),
                  onTap: category == null ? null : () => openCategory(context, category),
                ),
                if (!saysOrigin) const _Row(label: 'Origin', value: 'China'),
                for (final (label, value) in attributes) _Row(label: label, value: value),
                if (_p.reference != null) _Row(label: 'Reference', value: _p.reference!),
              ]),
            ),
            if (options.isNotEmpty)
              _Section(
                title: 'Options',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (label, list) in options) _Options(label: label, options: list),
                ]),
              ),
            if (chart != null && chart.rows.isNotEmpty)
              _Section(
                title: 'Size chart',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Table(
                      defaultColumnWidth: const IntrinsicColumnWidth(),
                      border: const TableBorder(horizontalInside: BorderSide(color: Color(0xFFF0F0F0))),
                      children: [
                        TableRow(
                          decoration: const BoxDecoration(color: C.tile),
                          children: [for (final h in chart.headers) _Cell(h, head: true)],
                        ),
                        for (final r in chart.rows) TableRow(children: [for (final c in r) _Cell(c)]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('Measurements as the factory gives them; the final specification is confirmed with your quote.', style: TextStyle(fontFamily: kMeFont, fontSize: 12, color: Color(0xFF999999))),
                ]),
              ),
            if (_d.paragraphs.isNotEmpty)
              _Section(
                title: 'Description',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final t in _d.paragraphs.take(4))
                    Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.5, color: C.meInk))),
                ]),
              ),
            // The supplier's other pictures: one row, each opening full screen, never a stack down the page.
            if (more.isNotEmpty)
              _Section(
                title: 'More pictures',
                child: SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: more.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) => GestureDetector(
                      onTap: () => _view(more, i),
                      child: SizedBox(width: 96, height: 96, child: NetImg(more[i], width: 96, radius: 8)),
                    ),
                  ),
                ),
              ),
            // How AFFHAN sources it, as Alibaba lists Shipping and Protections: what is done, not a promise in a box.
            _Section(
              child: Column(children: [
                const _Row(label: 'Sourcing', value: 'Verified factories in China'),
                const _Row(label: 'Quality', value: 'Inspected by our team before it ships'),
                _Row(label: 'Shipping', value: 'Door to door, customs handled', onTap: () => openShipping(context)),
              ]),
            ),
            if (_beside.isNotEmpty)
              _Section(
                title: 'Related categories',
                child: SizedBox(
                  height: 68 + 8 + MediaQuery.textScalerOf(context).scale(12) * 1.2 * 2 + 2,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _beside.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final c = _beside[i];
                      return GestureDetector(
                        onTap: () => openCategory(context, c),
                        child: SizedBox(
                          width: 72,
                          child: Column(children: [
                            Container(
                              width: 68,
                              height: 68,
                              decoration: const BoxDecoration(shape: BoxShape.circle, color: C.tile),
                              clipBehavior: Clip.antiAlias,
                              child: NetImg(c.displayThumbnail, width: 68),
                            ),
                            const SizedBox(height: 8),
                            Text(categoryLabel(c.name, _parent), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 12, height: 1.2, color: C.meText)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              ),
            if (similar == null || similar.isNotEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
                child: Text('Similar products', style: TextStyle(fontFamily: kMeFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.meInk)),
              ),
          ]),
        ),
        if (similar == null || similar.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8, mainAxisExtent: _SimilarCard.extent(context)),
              delegate: SliverChildBuilderDelegate((context, i) {
                if (similar == null) return Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)), padding: const EdgeInsets.all(8), child: const CardSkeleton());
                return _SimilarCard(product: similar[i]);
              }, childCount: similar == null ? 4 : similar.length),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: category == null
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () => openCategory(context, category),
                    child: Text('View all in ${categoryLabel(category.name, _parent)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, fontWeight: FontWeight.w600, color: C.brandDark)),
                  ),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: C.s100))),
          child: PrimaryButton(label: 'Inquire Now', icon: Icons.chevron_right_rounded, onPressed: () => showQuote(context, product: _p)),
        ),
      ),
    );
  }
}

/// A white band of the page, as Alibaba's sections: its title, if any, and what it holds.
class _Section extends StatelessWidget {
  const _Section({required this.child, this.title, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 12)});
  final String? title;
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        color: Colors.white,
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) ...[
            Text(title!, style: const TextStyle(fontFamily: kMeFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.meInk)),
            const SizedBox(height: 8),
          ],
          child,
        ]),
      );
}

/// One row: a grey label, its value (two lines of a long one, with More), and a chevron when it opens something.
class _Row extends StatefulWidget {
  const _Row({required this.label, required this.value, this.onTap});
  final String label, value;
  final VoidCallback? onTap;
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.35, color: C.meInk);
    final long = widget.value.length > 90;
    return InkWell(
      onTap: widget.onTap ?? (long ? () => setState(() => _open = !_open) : null),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 108, child: Padding(padding: const EdgeInsets.only(right: 10), child: Text(widget.label, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.35, color: Color(0xFF999999))))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.value, maxLines: long && !_open ? 2 : null, overflow: long && !_open ? TextOverflow.ellipsis : null, style: style),
              if (long) Text(_open ? 'Less' : 'More', style: const TextStyle(fontFamily: kMeFont, fontSize: 13, height: 1.6, fontWeight: FontWeight.w600, color: C.brandDark)),
            ]),
          ),
          if (widget.onTap != null) const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF999999)),
        ]),
      ),
    );
  }
}

/// An option list as Alibaba shows variations: its name with how many, then each as a tag; twelve, then the rest on
/// a tap.
class _Options extends StatefulWidget {
  const _Options({required this.label, required this.options});
  final String label;
  final List<String> options;
  @override
  State<_Options> createState() => _OptionsState();
}

class _OptionsState extends State<_Options> {
  bool _all = false;
  @override
  Widget build(BuildContext context) {
    final list = widget.options;
    final shown = _all ? list : list.take(12).toList();
    Widget tag(String text, {VoidCallback? onTap, bool more = false}) => GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: more ? Colors.white : C.tile, borderRadius: BorderRadius.circular(6), border: more ? Border.all(color: const Color(0xFFE0E0E0)) : null),
            child: Text(text, style: TextStyle(fontFamily: kMeFont, fontSize: 13, color: more ? C.brandDark : C.meInk)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${widget.label} (${list.length})', style: const TextStyle(fontFamily: kMeFont, fontSize: 14, color: Color(0xFF999999))),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in shown) tag(o),
          if (list.length > 12 && !_all) tag('+${list.length - 12} more', more: true, onTap: () => setState(() => _all = true)),
        ]),
      ]),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.head = false});
  final String text;
  final bool head;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(text, style: TextStyle(fontFamily: kMeFont, fontSize: 13, fontWeight: head ? FontWeight.w600 : FontWeight.w400, color: head ? C.meText : C.meInk)),
      );
}

/// The pictures on the whole screen, black behind them: swipe between them, pinch to look closer.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.urls, this.initial = 0});
  final List<String> urls;
  final int initial;
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _at = widget.initial;
  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    // On black, the phone's clock and icons in white (the app's white screens draw them dark).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark, systemNavigationBarColor: Colors.black, systemNavigationBarIconBrightness: Brightness.light),
      child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView.builder(
          controller: _pages,
          itemCount: widget.urls.length,
          onPageChanged: (i) => setState(() => _at = i),
          itemBuilder: (_, i) => InteractiveViewer(maxScale: 4, child: Center(child: NetImg(widget.urls[i], width: w, fit: BoxFit.contain))),
        ),
        SafeArea(
          child: Row(children: [
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white), tooltip: 'Close'),
            const Spacer(),
            if (widget.urls.length > 1) Padding(padding: const EdgeInsets.only(right: 16), child: Text('${_at + 1} / ${widget.urls.length}', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600))),
          ]),
        ),
      ]),
      ),
    );
  }
}

/// A similar product as Alibaba's "You may also like" draws one: white, the picture, the name.
class _SimilarCard extends StatelessWidget {
  const _SimilarCard({required this.product});
  final Product product;

  static double extent(BuildContext context) {
    final ts = MediaQuery.textScalerOf(context);
    return (MediaQuery.sizeOf(context).width - 28) / 2 + 8 + ts.scale(13.5) * 1.3 * 2 + 12;
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: product))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(aspectRatio: 1, child: NetImg(product.imageUrl, width: 180)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 13.5, height: 1.3, color: C.meInk)),
            ),
          ]),
        ),
      );
}

/// The products most like this one, in its own category: those with its own first words (fillers, colours, sizes and
/// audiences off; three, then two), then the category's best for its name, none twice, up to 24. Every product
/// matches its own full name, and nothing else does; and a category's newest alone can be anything filed there.
Future<List<Product>> similarTo(Product p, String? categoryWords) async {
  final w = _ownWords(p.name);
  final tries = <String>{if (w.length >= 3) w.take(3).join(' '), if (w.length >= 2) w.take(2).join(' '), ?categoryWords}.toList();
  if (tries.isEmpty) return const [];
  final reads = await Future.wait(tries.map((q) => Catalogue.products(categoryId: p.categoryId, query: q, limit: 24).then((l) => l, onError: (Object _) => const <Product>[])));
  final seen = <int>{p.id};
  return [for (final l in reads) ...l].where((x) => seen.add(x.id)).take(24).toList();
}

List<String> _ownWords(String name) => name
    .toLowerCase()
    .replaceAllMapped(RegExp(r"(\w)'s\b"), (m) => m[1]!)
    .split(RegExp(r'[^a-z0-9-]+'))
    .map((s) => s.replaceAll(RegExp(r'^-+|-+$'), ''))
    .where((s) => s.length >= 2 && !RegExp(r'\d').hasMatch(s) && !_notTheThing.contains(s))
    .toList();

/// Words in a product's name that do not say what it is.
const _notTheThing = {
  'the', 'a', 'an', 'and', 'or', 'of', 'to', 'in', 'on', 'at', 'by', 'for', 'with', 'without', 'from', 'is', 'are', //
  'fashion', 'casual', 'style', 'stylish', 'trendy', 'classic', 'hot', 'popular', 'cute', 'simple', 'elegant', 'luxury',
  'premium', 'creative', 'basic', 'lovers', 'new', 'newest', 'modern', 'minimalist', 'high', 'quality', 'best', 'top',
  'sale', 'wholesale', 'factory', 'original', 'genuine', 'real', 'brand', 'product', 'products', 'pcs', 'pc', 'piece',
  'pieces', 'pair', 'pairs', 'size', 'large', 'small', 'big', 'mini', 'plus', 'xl', 'xxl', 'men', 'mens', 'man', 'women',
  'womens', 'woman', 'ladies', 'lady', 'girls', 'boys', 'kids', 'unisex', 'adult', 'red', 'blue', 'black', 'white',
  'green', 'yellow', 'pink', 'purple', 'gold', 'golden', 'silver', 'brown', 'grey', 'gray', 'orange', 'beige', 'navy',
  'multicolor', 'colorful', 'transparent', 'clear', 'portable', 'multifunctional', 'multi', 'functional', 'household',
  'home', 'outdoor', 'indoor', 'summer', 'winter', 'spring', 'autumn',
};
