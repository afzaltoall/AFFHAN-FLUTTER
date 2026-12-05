import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/inquiries.dart';
import '../core/interests.dart';
import '../core/session.dart';
import '../data/countries.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'auth.dart';
import 'home.dart';
import 'me.dart';
import 'more.dart';
import 'product.dart';
import 'quote.dart';
import 'rankings.dart';
import 'search.dart';
import 'shell.dart';
import 'shipping.dart';

/// My AFFHAN in Alibaba's new My Alibaba (the owner, 2026-10-16, with its screenshots): who is signed in with
/// where goods go, help, the photo search and Settings at the top; Favourites, History and Inquiries; the profile to
/// complete; the account's inquiries at a glance; AFFHAN's services; and, at the foot, products inspired by what
/// the account has looked at.
class MyAffhanScreen extends StatefulWidget {
  const MyAffhanScreen({super.key});
  @override
  State<MyAffhanScreen> createState() => _MyAffhanScreenState();
}

class _MyAffhanScreenState extends State<MyAffhanScreen> {
  String? _for;
  Product? _lastViewed;
  bool _watchingInquiries = false;
  List<CategoryNode> _interests = [];
  Map<String, String> _labels = {};
  bool _personal = false;
  String? _picked;
  final _feed = <Product>[];
  int _page = 0, _seq = 0;
  bool _loading = false, _done = false;
  bool _awaiting = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    Session.I.addListener(_maybeReload);
    Interests.I.addListener(_interestsChanged);
    InquiryBook.I.addListener(_inquiriesChanged);
    Shell.tab.addListener(_shown);
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 900) _next();
    });
    _shown();
    _reload();
  }

  @override
  void dispose() {
    Session.I.removeListener(_maybeReload);
    Interests.I.removeListener(_interestsChanged);
    InquiryBook.I.removeListener(_inquiriesChanged);
    Shell.tab.removeListener(_shown);
    if (_watchingInquiries) InquiryBook.I.unwatch();
    super.dispose();
  }

  void _maybeReload() {
    if (Session.I.user?.id != _for) _reload();
    if (mounted) setState(() {});
  }

  void _inquiriesChanged() {
    if (mounted) setState(() {});
  }

  /// The tab in view: the account's inquiries kept live (the app's one list, InquiryBook), so the counts follow what
  /// the office does; out of view, left as they are.
  void _shown() {
    final inView = Shell.tab.value == 3;
    if (inView == _watchingInquiries) return;
    _watchingInquiries = inView;
    inView ? InquiryBook.I.watch() : InquiryBook.I.unwatch();
  }

  Future<void> _reload() async {
    _for = Session.I.user?.id;
    _lastViewed = _latest();
    // An account whose interests are not read yet: they arrive through _interestsChanged.
    if (Session.I.signedIn && !Interests.I.current) {
      _awaiting = true;
      Interests.I.load();
      return;
    }
    await _applyInterests();
  }

  Product? _latest() => Interests.I.current ? Interests.I.viewed.where((p) => p.imageUrl != null).firstOrNull : null;

  void _interestsChanged() {
    if (!mounted) return;
    if (_awaiting && Interests.I.current) {
      _awaiting = false;
      _applyInterests();
      return;
    }
    // Only the History tile follows the browsing: the tabs and the feed stay put under the reader until a refresh.
    setState(() => _lastViewed = _latest());
  }

  /// The tabs: the categories of what the account has looked at, latest first; for anyone else, the top families.
  Future<void> _applyInterests() async {
    final tree = await Catalogue.tree();
    final mine = Interests.I.current ? Interests.I.categories.take(6).toList() : <CategoryNode>[];
    final interests = mine.isNotEmpty ? mine : tree.where((n) => !n.promotedCopy && isGridEligibleRoot(n)).take(6).toList();
    final index = indexTree(tree);
    if (!mounted) return;
    setState(() {
      _labels = {for (final n in interests) n.id: categoryLabel(n.name, index[n.parentId]?.name)};
      _lastViewed = _latest();
      _interests = interests;
      _personal = mine.isNotEmpty;
      _picked = null;
    });
    _restartFeed();
  }

  void _restartFeed() {
    setState(() {
      _seq++;
      _feed.clear();
      _page = 0;
      _done = false;
      _loading = false;
    });
    _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    final mine = _seq;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      List<Product> got;
      if (_picked != null) {
        got = await Catalogue.products(categoryId: _picked, page: page, limit: 20);
      } else if (_personal) {
        // All, for an account with interests: a few from each, in turn.
        final per = (24 / _interests.length).ceil();
        final lists = await Future.wait(_interests.map((n) => Catalogue.products(categoryId: n.id, page: page, limit: per).catchError((_) => <Product>[])));
        got = [];
        for (var i = 0; i < per; i++) {
          for (final l in lists) {
            if (i < l.length) got.add(l[i]);
          }
        }
      } else {
        got = await Catalogue.products(limit: 24, exclude: _feed.map((p) => p.id).toList(), copyAs: 'me-feed');
      }
      if (mine != _seq || !mounted) return;
      final seen = _feed.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _feed.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 8) _done = true;
      });
    } catch (_) {
      if (mine == _seq && mounted) setState(() => _done = true);
    } finally {
      if (mine == _seq && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _gated(Widget page, String why) async {
    if (await requireSignIn(context, why) && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final u = Session.I.user;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      body: AffhanRefresh(
        onRefresh: () async {
          if (Session.I.signedIn) await Session.I.refresh().catchError((_) => null);
          await Interests.I.load();
          await _reload();
        },
        child: CustomScrollView(controller: _scroll, physics: AffhanRefresh.physics, slivers: [
          SliverToBoxAdapter(child: _header(u)),
          SliverToBoxAdapter(child: _tiles()),
          if (u != null) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), child: ProfileCard(user: u, card: true))),
          SliverToBoxAdapter(child: _inquiriesCard()),
          SliverToBoxAdapter(child: _services()),
          SliverToBoxAdapter(child: _more()),
          SliverToBoxAdapter(child: _interestsHead()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: _InterestCard.extent(context)),
              delegate: SliverChildBuilderDelegate((context, i) {
                if (i >= _feed.length) return const _WhiteCard(child: CardSkeleton());
                return _InterestCard(product: _feed[i]);
              }, childCount: _feed.isEmpty && !_done ? 4 : _feed.length),
            ),
          ),
          SliverToBoxAdapter(child: _loading && _feed.isNotEmpty ? const LoadingRow() : const SizedBox(height: 24)),
        ]),
      ),
    );
  }

  Widget _header(Profile? u) {
    final country = u?.address.country;
    final iso = country == null ? null : kCountries.where((c) => c.name.toLowerCase() == country.toLowerCase()).firstOrNull;
    return Container(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 12, 8, 8),
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFE7F3F6), Color(0xFFF5F6F8)])),
      child: Row(children: [
        GestureDetector(
          onTap: () => u == null ? requireSignIn(context, 'Sign in to AFFHAN') : Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
          child: Avatar(image: u?.profileImage, size: 56),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: u == null
              ? GestureDetector(
                  onTap: () => requireSignIn(context, 'Sign in to AFFHAN'),
                  child: const Text('Sign in or Register', style: TextStyle(fontFamily: kMeFont, fontSize: 19, fontWeight: FontWeight.w700, color: C.meInk)),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  GestureDetector(
                    onTap: () => showAccounts(context),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 19, fontWeight: FontWeight.w700, color: C.meInk))),
                      const SizedBox(width: 2),
                      const Icon(Icons.keyboard_arrow_down_rounded, color: C.meInk),
                    ]),
                  ),
                  const SizedBox(height: 3),
                  GestureDetector(
                    onTap: () => editAddress(context),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.location_on_outlined, size: 15, color: C.s500),
                      const SizedBox(width: 3),
                      Text(iso == null ? 'Add where goods go' : 'Deliver to ', style: const TextStyle(fontFamily: kMeFont, fontSize: 13, color: C.s500)),
                      if (iso != null) Text('${iso.flag} ${iso.iso.toUpperCase()}', style: const TextStyle(fontFamily: kMeFont, fontSize: 13, color: C.s700, decoration: TextDecoration.underline)),
                    ]),
                  ),
                ]),
        ),
        _HeadIcon(icon: Icons.headset_mic_outlined, tip: 'Help & Contact', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactScreen()))),
        _HeadIcon(icon: Icons.document_scanner_outlined, tip: 'Search by photo', onTap: () => openPhotoSearch(context)),
        _HeadIcon(icon: Icons.settings_outlined, tip: 'Settings', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
      ]),
    );
  }

  Widget _tiles() {
    Widget tile(String label, Widget art, VoidCallback onTap) => Expanded(
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: SizedBox(
                height: 60,
                child: Row(children: [
                  const SizedBox(width: 10),
                  Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, fontWeight: FontWeight.w600, color: C.meInk))),
                  SizedBox(width: 34, height: 34, child: art),
                  const SizedBox(width: 8),
                ]),
              ),
            ),
          ),
        );
    Widget iconArt(IconData i) => Container(decoration: BoxDecoration(color: const Color(0xFFF2F3F7), borderRadius: BorderRadius.circular(10)), child: Icon(i, size: 21, color: C.meInk));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(children: [
        tile('Favourites', iconArt(Icons.favorite_border_rounded), () => _gated(const FavouritesScreen(), 'Sign in to see your favourites')),
        const SizedBox(width: 8),
        tile('History', _lastViewed != null ? NetImg(_lastViewed!.imageUrl, width: 40, radius: 10) : iconArt(Icons.schedule_rounded), () => _gated(const HistoryScreen(), 'Sign in to see your history')),
        const SizedBox(width: 8),
        tile('Inquiries', iconArt(Icons.chat_outlined), () => Shell.go(2)),
      ]),
    );
  }

  /// The account's requests at each step, in the steps' own order (as My Inquiries and the website show them): the old
  /// In Progress counts as Checked; the team's own messages are in View all.
  static const _steps = <(String, String)>[('PENDING', 'Received'), ('CHECKED', 'Checked'), ('CONFIRMED', 'Confirmed'), ('CLOSED', 'Closed')];

  Widget _inquiriesCard() {
    final rows = InquiryBook.I.rows ?? const <InquiryRow>[];
    final counts = <String, int>{};
    for (final r in rows) {
      final s = r.status == 'IN_PROGRESS' ? 'CHECKED' : r.status;
      counts[s] = (counts[s] ?? 0) + 1;
    }
    return _Section(
      title: 'My Inquiries',
      action: 'View all',
      onAction: () => Shell.go(2),
      child: rows.isEmpty
          ? InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showQuote(context),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(12)),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.verified_user_outlined, size: 18, color: C.meInk),
                    SizedBox(width: 6),
                    Expanded(child: Text.rich(TextSpan(text: 'Request a quote', style: TextStyle(fontWeight: FontWeight.w700), children: [TextSpan(text: ' on any product', style: TextStyle(fontWeight: FontWeight.w400))]), style: TextStyle(fontFamily: kMeFont, fontSize: 15, color: C.meInk))),
                  ]),
                  SizedBox(height: 6),
                  Text('Verified factories · Checked in China · Door-to-door shipping', style: TextStyle(fontFamily: kMeFont, fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF15803D))),
                ]),
              ),
            )
          : Row(children: [
              for (final s in _steps)
                Expanded(
                  child: InkWell(
                    onTap: () => Shell.go(2),
                    child: Column(children: [
                      Text('${counts[s.$1] ?? 0}', style: const TextStyle(fontFamily: kMeFont, fontSize: 20, fontWeight: FontWeight.w700, color: C.meInk)),
                      const SizedBox(height: 2),
                      Text(s.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 12, color: C.meText)),
                    ]),
                  ),
                ),
            ]),
    );
  }

  Widget _services() {
    final items = [
      (Icons.request_quote_outlined, 'Request for\nQuotation', () => showQuote(context)),
      (Icons.directions_boat_outlined, 'AFFHAN\nShipping', () => openShipping(context)),
      (Icons.emoji_events_outlined, 'Top\nRanking', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TopRankingScreen()))),
      (Icons.photo_camera_outlined, 'Search by\nphoto', () => openPhotoSearch(context)),
    ];
    return _Section(title: 'AFFHAN services', child: _IconRow(items: items));
  }

  Widget _more() {
    final items = [
      (Icons.info_outline_rounded, 'About Us', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen()))),
      (Icons.work_outline_rounded, 'Careers', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CareersScreen()))),
      (Icons.directions_boat_filled_outlined, 'My\nShipments', () => _gated(const ShipmentsScreen(), 'Sign in to see your shipments')),
      (Icons.help_outline_rounded, 'Help &\nContact', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactScreen()))),
    ];
    return _Section(title: 'More', child: Column(children: [_IconRow(items: items), const SizedBox(height: 8), const FollowAffhan()]));
  }

  Widget _interestsHead() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_personal ? 'Inspired by your interests' : 'Picked for you', style: const TextStyle(fontFamily: kMeFont, fontSize: 18, fontWeight: FontWeight.w700, color: C.meInk)),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            InkResponse(onTap: () => openSearch(context), radius: 20, child: const Padding(padding: EdgeInsets.only(right: 14, top: 6), child: Icon(Icons.search_rounded, size: 24, color: C.meInk))),
            _InterestTab(label: 'All', on: _picked == null, onTap: () {
              if (_picked == null) return;
              _picked = null;
              _restartFeed();
            }),
            for (final n in _interests)
              _InterestTab(label: _labels[n.id] ?? n.name, on: _picked == n.id, onTap: () {
                if (_picked == n.id) return;
                _picked = n.id;
                _restartFeed();
              }),
            const SizedBox(width: 16),
          ]),
        ),
      ]),
    );
  }
}

class _HeadIcon extends StatelessWidget {
  const _HeadIcon({required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => IconButton(onPressed: onTap, tooltip: tip, icon: Icon(icon, size: 25, color: C.meInk));
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.action, this.onAction});
  final String title;
  final Widget child;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontFamily: kMeFont, fontSize: 18, fontWeight: FontWeight.w700, color: C.meInk))),
          if (action != null)
            InkWell(
              onTap: onAction,
              child: Row(children: [Text(action!, style: const TextStyle(fontFamily: kMeFont, fontSize: 13.5, color: C.meText)), const Icon(Icons.chevron_right_rounded, size: 20, color: C.meText)]),
            ),
        ]),
        const SizedBox(height: 12),
        child,
      ]),
    );
  }
}

class _IconRow extends StatelessWidget {
  const _IconRow({required this.items});
  final List<(IconData, String, VoidCallback)> items;
  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final i in items)
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: i.$3,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                Icon(i.$1, size: 27, color: C.meInk),
                const SizedBox(height: 6),
                Text(i.$2, textAlign: TextAlign.center, style: const TextStyle(fontFamily: kMeFont, fontSize: 12, height: 1.25, color: C.meText)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _InterestTab extends StatelessWidget {
  const _InterestTab({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(right: 22),
        child: IntrinsicWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            Text(label, style: TextStyle(fontFamily: kMeFont, fontSize: 15, fontWeight: on ? FontWeight.w700 : FontWeight.w400, color: on ? C.meInk : C.meText)),
            const SizedBox(height: 6),
            Container(height: 3, decoration: BoxDecoration(color: on ? C.meInk : Colors.transparent, borderRadius: BorderRadius.circular(99))),
          ]),
        ),
      ),
    );
  }
}

class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.all(8), child: child);
}

/// A product as Alibaba's "Inspired by your interests" draws one: white, the picture, the name, its category.
class _InterestCard extends StatelessWidget {
  const _InterestCard({required this.product});
  final Product product;

  /// Its height on this screen: the square picture as wide as the card, then the name's two lines and the
  /// category's one at the reader's text size. A fixed 250 cut the category off on a 411-point-wide phone.
  static double extent(BuildContext context) {
    final ts = MediaQuery.textScalerOf(context);
    return (MediaQuery.sizeOf(context).width - 30) / 2 + 8 + ts.scale(14) * 1.3 * 2 + 4 + ts.scale(12) * 1.4 + 12;
  }
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: product))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(aspectRatio: 1, child: NetImg(product.imageUrl, width: 180)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.3, color: C.meInk)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
            child: Text(product.chip, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 12, color: Color(0xFF999999))),
          ),
        ]),
      ),
    );
  }
}

/// Alibaba's "Switch account": the accounts signed in on this phone, the one in use ticked, and Add account.
Future<void> showAccounts(BuildContext context) {
  String mask(String? e) {
    if (e == null || !e.contains('@')) return e ?? '';
    final at = e.indexOf('@');
    final head = e.substring(0, at);
    return '${head.length <= 3 ? head : head.substring(0, 3)}***${e.substring(at)}';
  }

  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
          child: Row(children: [
            const Expanded(child: Text('Switch account', textAlign: TextAlign.center, style: TextStyle(fontFamily: kMeFont, fontSize: 18, fontWeight: FontWeight.w700, color: C.meInk))),
            IconButton(onPressed: () => Navigator.pop(sheet), icon: const Icon(Icons.close_rounded), tooltip: 'Close'),
          ]),
        ),
        for (final a in Session.I.accounts)
          ListTile(
            leading: CircleAvatar(backgroundColor: const Color(0xFFE3F2F6), child: Text(a.name.isEmpty ? '?' : a.name[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w700, color: C.brandDark))),
            title: Text(a.name, style: const TextStyle(fontFamily: kMeFont, fontWeight: FontWeight.w700)),
            subtitle: Text(mask(a.email)),
            trailing: a.id == Session.I.user?.id ? const Icon(Icons.check_rounded, color: C.brandDark) : null,
            onTap: () async {
              Navigator.pop(sheet);
              if (a.id == Session.I.user?.id) return;
              try {
                await Session.I.switchTo(a);
              } on ApiException catch (e) {
                if (context.mounted) toast(context, e.message);
              }
            },
          ),
        const Divider(indent: 20, endIndent: 20),
        ListTile(
          leading: const CircleAvatar(backgroundColor: Colors.white, child: Icon(Icons.add_rounded, color: C.meInk)),
          title: const Text('Add account', style: TextStyle(fontFamily: kMeFont, fontWeight: FontWeight.w600)),
          onTap: () {
            Navigator.pop(sheet);
            Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const SignInScreen(reason: 'Sign in to another account'), fullscreenDialog: true));
          },
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
}

/// The account's Profile, as Alibaba's: the picture, the name and where goods go; then each detail with its form;
/// and the ways in connected to it.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(title: const Text('Profile', style: TextStyle(fontFamily: kMeFont, fontSize: 18, fontWeight: FontWeight.w700, color: C.meInk)), centerTitle: true, backgroundColor: Colors.white),
      body: ListenableBuilder(
        listenable: Session.I,
        builder: (context, _) {
          final u = Session.I.user;
          if (u == null) return const SizedBox.shrink();
          final country = u.address.country;
          final c = country == null ? null : kCountries.where((k) => k.name.toLowerCase() == country.toLowerCase()).firstOrNull;
          final google = u.authProvider.contains('GOOGLE');
          Widget row(String label, String value, VoidCallback onTap, {bool missing = false}) => Material(
                color: Colors.white,
                child: InkWell(
                  onTap: onTap,
                  child: Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0)))),
                    child: Row(children: [
                      Text(label, style: const TextStyle(fontFamily: kMeFont, fontSize: 16, color: C.meInk)),
                      const SizedBox(width: 16),
                      Expanded(child: Text(value, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: kMeFont, fontSize: 14.5, color: missing ? const Color(0xFFE5532D) : C.meText))),
                      const Icon(Icons.chevron_right_rounded, color: C.meText),
                    ]),
                  ),
                ),
              );
          return ListView(padding: EdgeInsets.only(bottom: 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              child: Row(children: [
                Avatar(image: u.profileImage, size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(u.name, style: const TextStyle(fontFamily: kMeFont, fontSize: 19, fontWeight: FontWeight.w700, color: C.meInk)),
                    const SizedBox(height: 4),
                    Text(c == null ? 'Add your address' : '${c.flag}  ${c.iso.toUpperCase()}', style: const TextStyle(fontFamily: kMeFont, fontSize: 14, color: C.meText)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            row('Full name', u.name, () => editName(context)),
            row('Email', u.email ?? 'Add', () {}),
            row('Phone number', u.phone ?? 'Incomplete', () => editPhone(context), missing: u.phone == null),
            row('Company', u.companyName ?? 'Incomplete', () => editCompany(context), missing: u.companyName == null),
            row('Address', u.address.isComplete ? u.address.oneLine : 'Incomplete', () => editAddress(context), missing: !u.address.isComplete),
            row(u.hasPassword ? 'Change password' : 'Set a password', '', () => editPassword(context)),
            const SizedBox(height: 10),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Connected accounts', style: TextStyle(fontFamily: kMeFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.meInk)),
                SizedBox(height: 4),
                Text('For faster sign-in, connect your AFFHAN account to these accounts', style: TextStyle(fontFamily: kMeFont, fontSize: 13, color: C.meText)),
              ]),
            ),
            Material(
              color: Colors.white,
              child: ListTile(
                leading: const Text('G', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF4285F4))),
                title: const Text('Google', style: TextStyle(fontFamily: kMeFont, fontSize: 16, color: C.meInk)),
                trailing: Text(google ? 'Connected' : 'Sign in with Google once to connect', style: const TextStyle(fontFamily: kMeFont, fontSize: 13.5, color: C.meText)),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
