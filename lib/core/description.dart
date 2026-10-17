import 'dart:math' as math;

/// A supplier's description (EPROLO's HTML), read as the website reads it (src/lib/productDescription.ts): its
/// attributes as a label and a value, a size chart, its prose, and the pictures it carries. Nothing of the
/// supplier's markup is drawn: the owner found the description as the supplier wrote it, lines of "Material:
/// Plastic/Plastic", a colour list run on for twelve lines and a stack of pictures with gaps, read as no page at all
/// (2026-10-16).
class ParsedDescription {
  const ParsedDescription({this.specs = const [], this.sizeChart, this.paragraphs = const [], this.images = const []});

  /// "Fabric: Polyester" pairs, in the order given.
  final List<(String, String)> specs;

  /// A real size chart: its head row and its body rows, when there is one.
  final ({List<String> headers, List<List<String>> rows})? sizeChart;

  /// Prose that was not a table or an attribute.
  final List<String> paragraphs;

  /// The pictures it carries, each once.
  final List<String> images;
}

String _decode(String s) => s
    .replaceAll(RegExp('&nbsp;', caseSensitive: false), ' ')
    .replaceAll(RegExp('&amp;', caseSensitive: false), '&')
    .replaceAll(RegExp('&lt;', caseSensitive: false), '<')
    .replaceAll(RegExp('&gt;', caseSensitive: false), '>')
    .replaceAll(RegExp('&quot;', caseSensitive: false), '"')
    .replaceAll(RegExp('&#39;|&apos;', caseSensitive: false), "'")
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));

/// A cell down to its text: tags off, entities decoded, then tags off again (some descriptions carry their markup
/// entity-encoded, and decoding makes it real after the first pass).
String _text(String html) => _decode(html.replaceAll(RegExp(r'<[^>]+>'), ' ')).replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

List<List<String>> _rows(String table) {
  final rows = <List<String>>[];
  for (final tr in RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false).allMatches(table)) {
    final cells = RegExp(r'<(td|th)\b[^>]*>([\s\S]*?)</\1>', caseSensitive: false).allMatches(tr[1]!).map((c) => _text(c[2]!)).toList();
    if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
  }
  return rows;
}

final _kv = RegExp(r'^\s*([^:：.!?]{2,40})[:：]\s*(.+)$');

ParsedDescription parseDescription(String? html) {
  if (html == null || html.trim().isEmpty) return const ParsedDescription();
  final specs = <(String, String)>[];
  ({List<String> headers, List<List<String>> rows})? chart;
  final seen = <String>{};

  for (final t in RegExp(r'<table\b[^>]*>([\s\S]*?)</table>', caseSensitive: false).allMatches(html)) {
    final rows = _rows(t[0]!);
    if (rows.isEmpty) continue;
    final widest = rows.map((r) => r.length).reduce(math.max);
    if (widest <= 2) {
      // An attribute table: label and value.
      for (final r in rows) {
        if (r.length < 2) continue;
        final label = r[0].replaceFirst(RegExp(r'[:：]\s*$'), '').trim();
        final value = r[1].trim();
        if (label.isEmpty || value.isEmpty || !seen.add(label.toLowerCase())) continue;
        specs.add((label, value));
      }
    } else if (chart == null) {
      // The first wide table is the size chart, its short rows padded so the grid stays square.
      List<String> pad(List<String> r) => List.generate(widest, (i) => i < r.length ? r[i] : '');
      chart = (headers: pad(rows.first), rows: rows.skip(1).map(pad).toList());
    }
  }

  // Outside the tables, one paragraph per attribute ("Fabric: Polyester"), EPROLO's other layout; the rest prose.
  // Unlike the website, an attribute's value is kept however long (a colour list of fifteen): the page shows it
  // short, with More, rather than as a paragraph.
  final prose = <String>[];
  final outside = html.replaceAll(RegExp(r'<table\b[\s\S]*?</table>', caseSensitive: false), ' ');
  for (final p in RegExp(r'<(p|li|div|h[1-6])\b[^>]*>([\s\S]*?)</\1>', caseSensitive: false).allMatches(outside)) {
    final text = _text(p[2]!);
    if (text.isEmpty) continue;
    final kv = _kv.firstMatch(text);
    // "Note: the size is measured by hand..." is a remark to read, not an attribute of the product.
    final remark = kv != null && RegExp(r'^(notes?|tips?|warm tips?|remarks?|attention|reminder|warning|kind reminder)$', caseSensitive: false).hasMatch(kv[1]!.trim());
    if (kv != null && !remark && kv[2]!.trim().isNotEmpty) {
      final label = kv[1]!.trim();
      if (seen.add(label.toLowerCase())) specs.add((label, kv[2]!.trim()));
      continue;
    }
    if (text.length < 12 || prose.contains(text)) continue;
    prose.add(text);
  }
  if (specs.isEmpty && chart == null && prose.isEmpty) {
    final flat = _text(html);
    if (flat.length >= 12) prose.add(flat);
  }

  final images = <String>[];
  for (final m in RegExp(r'''<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']''', caseSensitive: false).allMatches(html)) {
    final src = _decode(m[1]!).trim().replaceFirst(RegExp(r'^//'), 'https://');
    if (src.startsWith('http') && !images.contains(src)) images.add(src);
  }
  return ParsedDescription(specs: specs, sizeChart: chart, paragraphs: prose, images: images);
}

/// An attribute that lists the product's options (a colour list, the sizes): three or more of them, each as short
/// as the page can show. "Christmas Series [Red Snowman] Color Box, Christmas Series [Elk] Color Box" reads as
/// Red Snowman, Elk.
List<String>? optionsOf(String label, String value) {
  if (!RegExp(r'colou?r|size|style|pattern|model|specification|type', caseSensitive: false).hasMatch(label)) return null;
  final parts = value.split(RegExp(r'\s*[,;，]\s*')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  if (parts.length < 3) return null;
  final bracketed = parts.every((s) => RegExp(r'\[[^\]]+\]').hasMatch(s));
  final named = bracketed ? parts.map((s) => RegExp(r'\[([^\]]+)\]').firstMatch(s)![1]!.trim()).toList() : parts;
  final seen = <String>{};
  return named.where((s) => seen.add(s.toLowerCase())).toList();
}
