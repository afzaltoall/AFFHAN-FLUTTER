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

/// A product's own page: its pictures, its name and reference, what the supplier says of it, Inquire Now at the
/// foot; then what to ask us about it, the categories beside its own and the products most like it (the owner,
/// 2026-10-16: past the name the page felt empty, most products having no description). No price, ever: AFFHAN
/// quotes.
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

  void _ask(String message) => showQuote(context, product: _p, message: message);

  @override
  Widget build(BuildContext context) {
    final pics = _p.gallery;
    final w = MediaQuery.sizeOf(context).width;
    final similar = _similar;
    return Scaffold(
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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Its category, which opens it.
              GestureDetector(
                onTap: _category == null ? null : () => openCategory(context, _category!),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: C.brand.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(_p.chip.toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: C.brandDark)),
                    if (_category != null) const Icon(Icons.chevron_right_rounded, size: 15, color: C.brandDark),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              Text(_p.name, style: const TextStyle(fontSize: 19, height: 1.35, fontWeight: FontWeight.w800, color: C.ink, letterSpacing: -0.2)),
              if (_p.reference != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Ref. ${_p.reference}', style: const TextStyle(fontSize: 12.5, color: C.s500))),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.s100)),
                child: const Row(children: [
                  Icon(Icons.verified_outlined, color: C.brandDark),
                  SizedBox(width: 10),
                  Expanded(child: Text('Sourced from verified factories, checked by our team in China before it ships to you.', style: TextStyle(fontSize: 13, height: 1.45, color: C.s600))),
                ]),
              ),
              if (_p.description != null) ...[
                const SizedBox(height: 20),
                const Text('Details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: C.s900)),
                const SizedBox(height: 8),
                DefaultTextStyle.merge(style: const TextStyle(fontSize: 14, height: 1.5, color: C.s700), child: HtmlWidget(_p.description!)),
              ],
              const SizedBox(height: 22),
              const Text('Ask us about it', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: C.s900)),
              const SizedBox(height: 4),
              const Text('Our team in China answers with a quote.', style: TextStyle(fontSize: 12.5, color: C.s500)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _Ask(icon: Icons.request_quote_outlined, label: 'Best price for my quantity', onTap: () => _ask('Please quote your best price for the quantity I need.')),
                _Ask(icon: Icons.inventory_2_outlined, label: 'Can I get a sample?', onTap: () => _ask('Can I order a sample before a full order?')),
                _Ask(icon: Icons.brush_outlined, label: 'Custom logo or packaging', onTap: () => _ask('Can you add my logo or make custom packaging for this?')),
                _Ask(icon: Icons.local_shipping_outlined, label: 'Shipping to my country', onTap: () => _ask('What would shipping to my country cost, and how long would it take?')),
              ]),
              if (_beside.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Text('Related categories', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: C.s900)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 72 + 8 + MediaQuery.textScalerOf(context).scale(12) * 1.2 * 2 + 2,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _beside.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final c = _beside[i];
                      return GestureDetector(
                        onTap: () => openCategory(context, c),
                        child: SizedBox(
                          width: 76,
                          child: Column(children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: C.s100, border: Border.all(color: const Color(0xB3E2E8F0))),
                              clipBehavior: Clip.antiAlias,
                              child: NetImg(c.displayThumbnail, width: 72),
                            ),
                            const SizedBox(height: 8),
                            Text(categoryLabel(c.name, _parent), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.2, color: C.s700)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (similar == null || similar.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Text('Similar products', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: C.s900)),
                const SizedBox(height: 12),
              ],
            ]),
          ),
        ),
        if (similar == null || similar.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
              delegate: SliverChildBuilderDelegate((context, i) {
                if (similar == null) return const CardSkeleton();
                final p = similar[i];
                return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
              }, childCount: similar == null ? 4 : similar.length),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
            child: _category == null
                ? const SizedBox.shrink()
                : OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: const StadiumBorder(), side: const BorderSide(color: C.s200), foregroundColor: C.brandDark, textStyle: const TextStyle(fontFamily: kFont, fontSize: 14, fontWeight: FontWeight.w800)),
                    onPressed: () => openCategory(context, _category!),
                    child: Text('View all in ${categoryLabel(_category!.name, _parent)}', maxLines: 1, overflow: TextOverflow.ellipsis),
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

/// A question to ask about the product, the quote form opened with it already written.
class _Ask extends StatelessWidget {
  const _Ask({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: C.s200)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: C.brandDark),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.s800)),
            ]),
          ),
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
