import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../theme.dart';
import '../widgets/no_internet.dart';
import '../widgets/ui.dart';
import 'delete_account.dart';
import 'more.dart';

/// The Privacy Policy and the Terms & Conditions as the app's own screens (2026-12-03). They had opened the website's
/// pages in a browser view, with the site's search bar, its tabs and "Sign in to track your quotes" round them, to
/// someone signed in to the app. The text is the website's own (`/api/mobile/legal/<doc>/`, from lib/site-legal.ts there),
/// read when the screen opens, so the app always shows what the website says, without what concerns only the website.
enum LegalDoc {
  privacy('privacy', 'Privacy Policy', '/privacy-policy/'),
  terms('terms', 'Terms & Conditions', '/terms-conditions/');

  const LegalDoc(this.slug, this.title, this.path);
  final String slug, title;

  /// Its page on the website, for when the app cannot read it (no connection, or a website without the app's copy).
  final String path;
}

/// Opens one of the two documents.
void openLegal(BuildContext context, LegalDoc doc) => Navigator.push(context, MaterialPageRoute(builder: (_) => LegalScreen(doc: doc)));

class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;
  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

/// Each document as last read, for this run of the app: a second visit opens at once.
final _kept = <LegalDoc, Map<String, dynamic>>{};

class _LegalScreenState extends State<LegalScreen> {
  Map<String, dynamic>? _doc;
  String? _error;
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _doc = _kept[widget.doc];
    Offline.back.addListener(_cameBack);
    _read();
  }

  @override
  void dispose() {
    Offline.back.removeListener(_cameBack);
    _scroll.dispose();
    super.dispose();
  }

  /// The connection is back (core/offline.dart): a document that could not open opens now, by itself.
  void _cameBack() {
    if (mounted && _error != null) _retry();
  }

  void _retry() {
    setState(() => _error = null);
    _read();
  }

  Future<void> _read() async {
    try {
      final j = await Api.get('/mobile/legal/${widget.doc.slug}/') as Map<String, dynamic>;
      final doc = j['document'] as Map<String, dynamic>;
      _kept[widget.doc] = doc;
      if (mounted) setState(() => _doc = doc);
    } on ApiException catch (e) {
      if (mounted && _doc == null) setState(() => _error = e.message);
    } catch (_) {
      if (mounted && _doc == null) setState(() => _error = 'Could not open this just now. Please try again.');
    }
  }

  /// A link in the text: the screens the app has, in the app; anything else on the website.
  void _open(String href) {
    switch (href) {
      case '/privacy-policy/':
        if (widget.doc != LegalDoc.privacy) openLegal(context, LegalDoc.privacy);
      case '/terms-conditions/':
        if (widget.doc != LegalDoc.terms) openLegal(context, LegalDoc.terms);
      case '/contact/':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactScreen()));
      case '/delete-account/':
        if (Session.I.signedIn) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const DeleteAccountScreen()));
        } else {
          openWeb(context, href);
        }
      default:
        href.startsWith('/') ? openWeb(context, href) : openExternal(context, href);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar(widget.doc.title),
      body: doc == null
          ? _error != null
                // No connection: the no-internet screen. Otherwise never a dead end: the same document on the
                // website, a press away.
                ? LoadFailed(
                    onRetry: _retry,
                    other: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        EmptyState(
                          icon: Icons.wifi_off_rounded,
                          title: 'Could not open the ${widget.doc.title}',
                          text: _error!,
                          action: 'Try again',
                          onAction: _retry,
                        ),
                        TextButton(onPressed: () => openWeb(context, widget.doc.path), child: const Text('Open on the website')),
                      ],
                    ),
                  )
                : const Center(child: CircularProgressIndicator())
          : _document(doc),
    );
  }

  Widget _document(Map<String, dynamic> doc) {
    final sections = ((doc['sections'] as List?) ?? const []).cast<Map<String, dynamic>>();
    // Every section built at once (a document, not a feed), so Contents can take the reader to the last of them: a
    // lazy list had not built the far ones yet, and a press on them did nothing.
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The title is the bar's already: said once (the owner's rule, never the same thing twice on a page).
          _Band(children: [Text('Last updated ${doc['updated'] ?? ''}', style: _note)]),
          // The sections by name, each a press to it: a long document read on a phone.
          _Band(
            title: 'Contents',
            children: [
              for (var i = 0; i < sections.length; i++)
                InkWell(
                  onTap: () {
                    final c = _keys[sections[i]['id']]?.currentContext;
                    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      border: i == sections.length - 1 ? null : const Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text('${sections[i]['title']}', style: _rowTitle)),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: C.meText),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          for (final s in sections) _section(s),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Center(
              child: TextButton(
                onPressed: () => openExternal(context, '${doc['url'] ?? '$kSite/${widget.doc.slug}'}'),
                child: const Text('Open on the website'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(Map<String, dynamic> s) {
    final key = _keys.putIfAbsent('${s['id']}', () => GlobalKey());
    final blocks = ((s['blocks'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final action = s['action'] as Map<String, dynamic>?;
    return _Band(
      key: key,
      children: [
        Text('${s['title']}', style: _section16),
        const SizedBox(height: 3),
        Text('${s['description']}', style: _note),
        const SizedBox(height: 12),
        for (var i = 0; i < blocks.length; i++) ...[if (i > 0) SizedBox(height: blocks[i]['kind'] == 'h' ? 14 : 10), _block(blocks[i])],
        if (action != null) ...[
          const SizedBox(height: 14),
          InkWell(
            onTap: () => _open('${action['href']}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Text(
                    '${action['text']}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.brandDark),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, size: 20, color: C.brandDark),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _block(Map<String, dynamic> b) {
    switch (b['kind']) {
      case 'h':
        return Text('${b['text']}', style: _rowTitle);
      case 'list':
        final items = ((b['items'] as List?) ?? const []).map((e) => '$e').toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 8, right: 10, left: 2),
                      child: SizedBox(
                        width: 5,
                        height: 5,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: C.brandDark, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                    Expanded(child: Text(items[i], style: _body)),
                  ],
                ),
              ),
          ],
        );
      default:
        final link = b['link'] as Map<String, dynamic>?;
        if (link == null) return Text('${b['text']}', style: _body);
        return Text.rich(
          TextSpan(
            style: _body,
            children: [
              TextSpan(text: '${b['text']}'),
              TextSpan(
                text: '${link['text']}',
                style: const TextStyle(fontWeight: FontWeight.w600, color: C.brandDark),
                recognizer: TapGestureRecognizer()..onTap = () => _open('${link['href']}'),
              ),
              if (b['after'] != null) TextSpan(text: '${b['after']}'),
            ],
          ),
        );
    }
  }
}

// The app's own way of laying out a page (About Us, Help & Contact): white bands on grey, the title in 18, sections in
// 16, text in 14. The grey under a title is #666, at text contrast.
const _section16 = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _body = TextStyle(fontSize: 14, height: 1.55, color: Color(0xFF333333));
const _rowTitle = TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFF222222));
const _note = TextStyle(fontSize: 13, height: 1.4, color: C.meText);

class _Band extends StatelessWidget {
  const _Band({super.key, required this.children, this.title});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 8),
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[Text(title!, style: _section16), const SizedBox(height: 4)],
        ...children,
      ],
    ),
  );
}
