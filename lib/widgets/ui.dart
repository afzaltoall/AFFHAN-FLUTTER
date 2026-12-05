import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';

/// A picture from the catalogue at the width it is drawn, through the website's CDN resizing.
class NetImg extends StatelessWidget {
  const NetImg(this.url, {super.key, this.width = 200, this.fit = BoxFit.cover, this.radius = 0, this.blend = false});
  final String? url;
  final double width;
  final BoxFit fit;
  final double radius;

  /// Multiplied into its grey tile, as the website's PhoneProductCard: a shot on white stays on the tile.
  final bool blend;

  /// Pictures that could not load: asked for again when the connection is back (core/offline.dart).
  static final _failed = <String>{};

  @override
  Widget build(BuildContext context) {
    final src = cdnUrl(url, cdnWidth(width, MediaQuery.devicePixelRatioOf(context)));
    final empty = Container(color: C.tile, alignment: Alignment.center, child: const Icon(Icons.image_outlined, color: C.s300, size: 28));
    if (src == null) return ClipRRect(borderRadius: BorderRadius.circular(radius), child: empty);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      // A picture that failed (offline) is a new one once the connection is back, so it loads; the others keep their
      // key and stay as they are.
      child: ValueListenableBuilder<int>(
        valueListenable: Offline.back,
        builder: (context, back, _) => CachedNetworkImage(
          key: ValueKey(_failed.contains(src) ? '$src#$back' : src),
          imageUrl: src,
          fit: fit,
          fadeInDuration: const Duration(milliseconds: 120),
          // No colour blending: the website's multiply left pictures blank on the phone (the owner, 2026-10-16).
          placeholder: (_, _) => Container(color: C.tile),
          errorWidget: (_, _, _) {
            _failed.add(src);
            return empty;
          },
        ),
      ),
    );
  }
}

/// The homepage's card (the website's ProductCard on a phone): the picture with its category chip and heart, the
/// name on two lines, and Inquire Now.
class GlassProductCard extends StatelessWidget {
  const GlassProductCard({super.key, required this.product, required this.onOpen, required this.onInquire});
  final Product product;
  final VoidCallback onOpen;
  final VoidCallback onInquire;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFFFFF), Color(0xFFF4FBFA)]),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x2694A3B8), width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x0F0F172A), blurRadius: 24, offset: Offset(0, 10))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                NetImg(product.imageUrl, width: 180),
                Positioned(right: 8, top: 8, child: HeartButton(productId: product.id)),
              ]),
            ),
            Container(
              color: const Color(0xFFEEF7F9),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Text(product.chip, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: C.brandDeep)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              // Alibaba's product names, measured on this phone: about 12.5 (14 had read as big).
              child: SizedBox(
                height: 33,
                child: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.3, color: Color(0xFF222222))),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 11),
              child: Material(
                color: Colors.white.withValues(alpha: 0.85),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.s200)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onInquire,
                  child: const SizedBox(
                    height: 34,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('Inquire Now', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.brandDark)),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, size: 17, color: C.brandDark),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The plain card of the categories screen and a category's page (the website's PhoneProductCard).
class PlainProductCard extends StatelessWidget {
  const PlainProductCard({super.key, required this.product, required this.onTap, this.width = 180});
  final Product product;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(aspectRatio: 1, child: NetImg(product.imageUrl, width: width, radius: 8, blend: true)),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w500, color: C.s800)),
        ),
      ]),
    );
  }
}

class CardSkeleton extends StatelessWidget {
  const CardSkeleton({super.key, this.glass = false});
  final bool glass;
  @override
  Widget build(BuildContext context) {
    final bar = BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Container(decoration: BoxDecoration(color: C.tile, borderRadius: BorderRadius.circular(glass ? 24 : 8)))),
      const SizedBox(height: 10),
      Container(height: 10, width: double.infinity, decoration: bar),
      const SizedBox(height: 6),
      FractionallySizedBox(widthFactor: 0.66, child: Container(height: 10, decoration: bar)),
    ]);
  }
}

/// Alibaba's "Loading" under a grid while more are on their way (the website's PhoneGridLoading).
class LoadingRow extends StatelessWidget {
  const LoadingRow({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Loading', style: TextStyle(fontSize: 14, color: C.s500)),
          SizedBox(width: 8),
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: C.s500)),
        ]),
      );
}

/// Save or unsave: signed out, it asks for a sign-in first.
class HeartButton extends StatelessWidget {
  const HeartButton({super.key, required this.productId, this.size = 34});
  final int productId;
  final double size;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Favourites.I,
      builder: (context, _) {
        final on = Favourites.I.has(productId);
        return Material(
          color: Colors.white.withValues(alpha: 0.92),
          shape: const CircleBorder(),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () async {
              if (!Session.I.signedIn) {
                final ok = await requireSignIn(context, 'Sign in to save products');
                if (!ok) return;
              }
              try {
                await Favourites.I.toggle(productId);
              } catch (e) {
                if (context.mounted) toast(context, '$e');
              }
            },
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: size * 0.55, color: on ? const Color(0xFFE11D48) : C.s500),
            ),
          ),
        );
      },
    );
  }
}

/// Set by the shell: opens the sign-in screen and answers whether someone is signed in once it closes.
late Future<bool> Function(BuildContext context, String why) requireSignIn;

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
}

/// A page of the website, as it is, in the phone's own browser view over the app.
Future<void> openWeb(BuildContext context, String path) async {
  final ok = await launchUrl(Uri.parse('$kSite$path'), mode: LaunchMode.inAppBrowserView);
  if (!ok && context.mounted) toast(context, 'Could not open that page.');
}

Future<void> openExternal(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, 'Could not open that on this phone.');
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false, this.color = C.brandDark, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: const TextStyle(fontFamily: kFont, fontSize: 15.5, fontWeight: FontWeight.w700)),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
            : Row(mainAxisSize: MainAxisSize.min, children: [Text(label), if (icon != null) ...[const SizedBox(width: 8), Icon(icon, size: 19)]]),
      ),
    );
  }
}

/// Every text field's touch elsewhere (onTapOutside): it lets go and the keyboard closes (the owner, 2026-11-17: "if
/// I select somewhere else that keyboard has to go"), as a browser does, which Flutter does by itself only on the
/// web and desktop. Other text fields count as inside, so going from one field of a form to the next keeps the
/// keyboard up; so does anything wrapped in a TextFieldTapRegion (a field's clear button, say).
void closeKeyboard(PointerDownEvent _) => FocusManager.instance.primaryFocus?.unfocus();

/// A labelled field as the website's forms draw them.
class Field extends StatelessWidget {
  const Field({super.key, required this.label, required this.controller, this.hint, this.required = false, this.keyboard, this.obscure = false, this.lines = 1, this.error, this.action, this.autofill, this.suffix, this.capital = TextCapitalization.none});
  final String label;
  final TextEditingController controller;
  final String? hint, error;
  final bool required, obscure;
  final TextInputType? keyboard;
  final int lines;
  final TextInputAction? action;
  final Iterable<String>? autofill;
  final Widget? suffix;
  final TextCapitalization capital;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(text: label, children: [if (required) const TextSpan(text: ' *', style: TextStyle(color: Color(0xFFEF4444)))]), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.s700)),
      const SizedBox(height: 7),
      TextField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: obscure,
        minLines: lines,
        maxLines: obscure ? 1 : lines,
        textInputAction: action,
        autofillHints: autofill,
        textCapitalization: capital,
        onTapOutside: closeKeyboard,
        style: const TextStyle(fontSize: 15, color: C.s900),
        decoration: inputDecoration(hint: hint, error: error, suffix: suffix),
      ),
    ]);
  }
}

InputDecoration inputDecoration({String? hint, String? error, Widget? suffix}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  return InputDecoration(
    hintText: hint,
    errorText: error,
    errorMaxLines: 3,
    suffixIcon: suffix,
    hintStyle: const TextStyle(color: C.s400, fontSize: 15),
    filled: true,
    fillColor: C.s50,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: b(C.s200),
    enabledBorder: b(C.s200),
    focusedBorder: b(C.brand, 1.6),
    errorBorder: b(const Color(0xFFF87171)),
    focusedErrorBorder: b(const Color(0xFFEF4444), 1.6),
  );
}

/// A sheet's handle, as the website's sheets have.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Container(margin: const EdgeInsets.only(top: 10, bottom: 8), width: 40, height: 5, decoration: BoxDecoration(color: C.s300, borderRadius: BorderRadius.circular(99))),
      );
}

/// The tab bar's icons: the website's own drawings (PhoneChrome.tsx), outlined, and filled with their inside in
/// white once current.
abstract final class TabIcons {
  static String home(bool on) => on
      ? '<svg viewBox="0 0 24 24"><path d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/><path d="M10.2 21v-6.6a.8.8 0 0 1 .8-.8h2a.8.8 0 0 1 .8.8V21z" fill="white"/></svg>'
      : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"/><path d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/></svg>';

  static String categories(bool on) =>
      '<svg viewBox="0 0 24 24" fill="${on ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="8" height="8" rx="0.5"/><rect x="13" y="3" width="8" height="8" rx="0.5"/><rect x="3" y="13" width="8" height="8" rx="0.5"/><circle cx="17" cy="17" r="3.8" fill="white"/><line x1="19.7" y1="19.7" x2="22" y2="22"/></svg>';

  static String inquiries(bool on) =>
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M22 17a2 2 0 0 1-2 2H6.828a2 2 0 0 0-1.414.586l-2.202 2.202A.71.71 0 0 1 2 21.286V5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2z" fill="${on ? 'currentColor' : 'none'}"/><g stroke="${on ? 'white' : 'currentColor'}"><path d="M7 11h10"/><path d="M7 15h6"/><path d="M7 7h8"/></g></svg>';

  static String me(bool on) => on
      ? '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="currentColor" stroke="currentColor" stroke-width="1.5"/><circle cx="12" cy="10" r="3" fill="white" stroke="white" stroke-width="0.5"/><path d="M7 20.662V19a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v1.662 A 10 10 0 0 1 7 20.662 Z" fill="white" stroke="white" stroke-width="0.5"/></svg>'
      : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><circle cx="12" cy="10" r="3"/><path d="M7 20.662V19a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v1.662"/></svg>';

  static Widget draw(String svg, Color color, {double size = 22}) => SvgPicture.string(svg, width: size, height: size, theme: SvgTheme(currentColor: color));
}

/// My AFFHAN's title bar (the website's MyAffhanMenu): a back arrow and the page's name, over a line.
class MeTitleBar extends StatelessWidget implements PreferredSizeWidget {
  const MeTitleBar({super.key, required this.title, this.back = true});
  final String title;
  final bool back;
  @override
  Size get preferredSize => const Size.fromHeight(54);
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54 + MediaQuery.paddingOf(context).top,
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: C.meLine))),
      child: Row(children: [
        if (back)
          InkResponse(
            onTap: () => Navigator.maybePop(context),
            radius: 22,
            child: const SizedBox(width: 40, height: 54, child: Icon(Icons.chevron_left_rounded, size: 30, color: C.meInk)),
          )
        else
          const SizedBox(width: 16),
        Expanded(child: Text(title, style: const TextStyle(fontFamily: kMeFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.meInk))),
      ]),
    );
  }
}

/// One of My AFFHAN's rows: a line icon, the label, a chevron.
class MeRow extends StatelessWidget {
  const MeRow({super.key, required this.label, required this.onTap, this.icon, this.trailing});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final String? trailing;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 60,
          child: Row(children: [
            if (icon != null) Padding(padding: const EdgeInsets.only(left: 19, right: 13), child: Icon(icon, size: 24, color: C.meInk)) else const SizedBox(width: 18),
            Expanded(child: Text(label, style: const TextStyle(fontFamily: kMeFont, fontSize: 15.4, color: C.meText))),
            if (trailing != null) Padding(padding: const EdgeInsets.only(right: 4), child: Text(trailing!, style: const TextStyle(fontFamily: kMeFont, fontSize: 13, color: Color(0xFF999999)))),
            const Padding(padding: EdgeInsets.only(right: 12), child: Icon(Icons.chevron_right_rounded, size: 26, color: C.meText)),
          ]),
        ),
      ),
    );
  }
}

class MeBand extends StatelessWidget {
  const MeBand({super.key});
  @override
  Widget build(BuildContext context) => Container(height: 11.5, color: C.meBand);
}

/// A plain page's top: a back arrow and a title, as the app's other pushed screens.
PreferredSizeWidget pageBar(String title, {List<Widget>? actions}) => AppBar(
      title: Text(title),
      actions: actions,
      bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1, color: C.s100)),
    );

/// A screen's message for an empty or failed list, with what to do.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.text, this.action, this.onAction});
  final IconData icon;
  final String title, text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 64, height: 64, decoration: const BoxDecoration(color: C.s100, shape: BoxShape.circle), child: Icon(icon, size: 30, color: C.s500)),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.s900)),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.45, color: C.s500)),
          if (action != null) ...[
            const SizedBox(height: 18),
            SizedBox(width: 220, child: PrimaryButton(label: action!, onPressed: onAction)),
          ],
        ]),
      ),
    );
  }
}

/// A count with its thousands marked, "6,050": always beside what it counts ("6,050 products"), as a bare figure on
/// a link reads as a price.
String fmtCount(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
