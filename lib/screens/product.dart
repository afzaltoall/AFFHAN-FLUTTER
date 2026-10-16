import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../core/api.dart';
import '../core/interests.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'quote.dart';

/// A product's own page: its pictures, its name and reference, what the supplier says of it, and Inquire Now at
/// the foot. No price, ever: AFFHAN quotes.
class ProductScreen extends StatefulWidget {
  const ProductScreen({super.key, required this.product});
  final Product product;
  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  late Product _p = widget.product;
  int _at = 0;

  @override
  void initState() {
    super.initState();
    Catalogue.product(widget.product.id).then((p) {
      if (mounted) setState(() => _p = p);
    }).catchError((_) {});
    // The customer's own trail (Browsing history), only when signed in.
    if (Session.I.signedIn) Api.post('/web/account/history/', {'productId': widget.product.id}).then((_) => Interests.I.touched()).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final pics = _p.gallery;
    final w = MediaQuery.sizeOf(context).width;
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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: C.brand.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(99)),
                child: Text(_p.chip.toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: C.brandDark)),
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
            ]),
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
