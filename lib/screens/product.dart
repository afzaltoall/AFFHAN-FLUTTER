import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../core/api.dart';
import '../core/interests.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'quote.dart';

/// A product's own page, in Alibaba's way of laying one out: the pictures; the name; its key attributes and how we
/// source it as plain rows, a grey label and its value; what the supplier says of it; the categories beside its own;
/// the products most like it; Inquire Now at the foot. Plain rows, not badges and boxed claims: the owner found
/// those read as generated (2026-10-16). No price, ever: AFFHAN quotes.
class ProductScreen extends StatefulWidget {
  const ProductScreen({super.key, required this.product});
  final Product product;
  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  late Product _p = widget.product;
  int _at = 0;

  CategoryNode? _category;
  String? _parent;
  List<CategoryNode> _beside = [];
  List<Product>? _similar;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    Catalogue.product(widget.product.id).then((p) {
      if (!mounted) return;
      setState(() => _p = p);
      _around();
    }).catchError((_) {});
    // The customer's own trail (Browsing history), only when signed in.
    if (Session.I.signedIn) Api.post('/web/account/history/', {'productId': widget.product.id}).then((_) => Interests.I.touched()).catchError((_) => null);
    _around();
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

  @override
  Widget build(BuildContext context) {
    final pics = _p.gallery;
    final w = MediaQuery.sizeOf(context).width;
    final similar = _similar;
    final category = _category;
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
                itemBuilder: (_, i) => Container(color: C.tile, child: NetImg(pics.isEmpty ? null : pics[i], width: w, fit: BoxFit.contain, blend: true)),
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
                const _Row(label: 'Origin', value: 'China'),
                if (_p.reference != null) _Row(label: 'Reference', value: _p.reference!),
              ]),
            ),
            // How AFFHAN sources it, as Alibaba lists Shipping and Protections: what is done, not a promise in a box.
            _Section(
              child: Column(children: [
                const _Row(label: 'Sourcing', value: 'Verified factories in China'),
                const _Row(label: 'Quality', value: 'Inspected by our team before it ships'),
                _Row(label: 'Shipping', value: 'Door to door, customs handled', onTap: () => openWeb(context, '/shipping/')),
              ]),
            ),
            if (_p.description != null)
              _Section(
                title: 'Details',
                child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.5, color: C.meInk), child: HtmlWidget(_p.description!)),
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

/// One row: a grey label, its value, and a chevron when it opens something.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.onTap});
  final String label, value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 92, child: Text(label, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.35, color: Color(0xFF999999)))),
            Expanded(child: Text(value, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.35, color: C.meInk))),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 20, color: Color(0xFF999999)),
          ]),
        ),
      );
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
