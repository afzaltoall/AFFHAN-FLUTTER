/// What the API answers, as the app reads it.
library;

String _s(dynamic v) => v == null ? '' : v.toString().trim();
String? _ns(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

int _i(dynamic v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

class Product {
  const Product({required this.id, required this.name, this.imageUrl, this.category, this.images = const [], this.description, this.reference, this.categoryId});

  final int id;
  final String name;
  final String? imageUrl;
  final String? category;
  final List<String> images;
  final String? description;
  final String? reference;
  final String? categoryId;

  /// The card's chip, as the website's ProductCard reads it.
  String get chip => (category == null || category!.isEmpty) ? 'Product' : category!;

  List<String> get gallery {
    final all = <String>[if (imageUrl != null) imageUrl!, ...images];
    final seen = <String>{};
    return all.where((u) => u.isNotEmpty && seen.add(u)).toList();
  }

  factory Product.fromJson(Map<String, dynamic> j) {
    final ref = j['categoryRef'];
    final imgs = j['allImages'];
    return Product(
      id: _i(j['id']),
      name: _s(j['name']),
      imageUrl: _ns(j['imageUrl']),
      category: _ns(ref is Map ? ref['name'] : null) ?? _ns(j['category']) ?? _ns(j['categoryName']),
      images: imgs is List ? imgs.map((e) => '$e').where((e) => e.isNotEmpty).toList() : const [],
      description: _ns(j['description']),
      reference: _ns(j['reference']),
      categoryId: _ns(j['categoryId']),
    );
  }
}

/// A category, as the website's lib/categoryTree.ts builds its tree from /api/categories/.
class CategoryNode {
  CategoryNode({required this.id, required this.name, this.parentId, this.thumbnailUrl, this.productCount = 0, this.displayAsTopLevel = false, this.displayLabel});

  final String id;
  String name;
  final String? parentId;
  final String? thumbnailUrl;
  final int productCount;
  final bool displayAsTopLevel;
  final String? displayLabel;
  List<CategoryNode> children = [];
  int recursiveProductCount = 0;
  String? displayThumbnail;
  bool promotedCopy = false;
  String? promotedParentName;

  factory CategoryNode.fromJson(Map<String, dynamic> j) => CategoryNode(
        id: _s(j['id']),
        name: _s(j['name']),
        parentId: _ns(j['parentId']),
        thumbnailUrl: _ns(j['thumbnailUrl']),
        productCount: _i(j['productCount']),
        displayAsTopLevel: j['displayAsTopLevel'] == true,
        displayLabel: _ns(j['displayLabel']),
      );

  CategoryNode _copy() => CategoryNode(id: id, name: name, parentId: parentId, thumbnailUrl: thumbnailUrl, productCount: productCount, displayAsTopLevel: displayAsTopLevel, displayLabel: displayLabel);
}

/// The website's MIN_ROOT_TILE_PRODUCTS: a top category this small gets no place of its own.
const kMinRootProducts = 25;

bool isGridEligibleRoot(CategoryNode n) => n.promotedCopy || n.recursiveProductCount >= kMinRootProducts;

List<CategoryNode> flattenLeaves(CategoryNode n) => n.children.isEmpty ? [n] : n.children.expand(flattenLeaves).toList();

/// buildCategoryTree: promoted copies at the top as well as in their place, counts summed up the tree, empty
/// branches dropped, each level largest first, each node pictured by itself or its biggest child.
List<CategoryNode> buildCategoryTree(List<CategoryNode> flat) {
  final byId = {for (final c in flat) c.id: c};
  final roots = <CategoryNode>[];
  for (final n in flat) {
    final p = n.parentId == null ? null : byId[n.parentId];
    if (p != null) {
      p.children.add(n);
    } else {
      roots.add(n);
    }
  }
  CategoryNode cloneForRoot(CategoryNode n, String parentName, {bool top = true}) {
    final c = n._copy()
      ..name = top ? (n.displayLabel ?? n.name) : n.name
      ..promotedCopy = top
      ..promotedParentName = top ? parentName : null;
    c.children = n.children.map((k) => cloneForRoot(k, parentName, top: false)).toList();
    return c;
  }

  for (final n in flat.where((c) => c.displayAsTopLevel)) {
    final p = n.parentId == null ? null : byId[n.parentId];
    if (p == null) continue;
    roots.add(cloneForRoot(n, p.name));
  }
  List<CategoryNode> finalize(List<CategoryNode> nodes) {
    for (final n in nodes) {
      n.children = finalize(n.children);
      n.recursiveProductCount = n.productCount + n.children.fold(0, (s, c) => s + c.recursiveProductCount);
      n.displayThumbnail = n.thumbnailUrl ?? n.children.where((c) => c.displayThumbnail != null).map((c) => c.displayThumbnail).firstOrNull;
    }
    final kept = nodes.where((n) => n.recursiveProductCount > 0).toList()..sort((a, b) => b.recursiveProductCount.compareTo(a.recursiveProductCount));
    return kept;
  }

  return finalize(roots);
}

CategoryNode? findNode(List<CategoryNode> nodes, String id) {
  for (final n in nodes) {
    if (n.id == id) return n;
    final f = findNode(n.children, id);
    if (f != null) return f;
  }
  return null;
}

class Address {
  const Address({this.line1, this.line2, this.city, this.state, this.postalCode, this.country});
  final String? line1, line2, city, state, postalCode, country;
  bool get isComplete => (line1 ?? '').isNotEmpty && (city ?? '').isNotEmpty && (country ?? '').isNotEmpty;
  String get oneLine => [line1, line2, city, state, postalCode, country].whereType<String>().where((s) => s.isNotEmpty).join(', ');
  factory Address.fromJson(dynamic j) => j is Map
      ? Address(line1: _ns(j['line1']), line2: _ns(j['line2']), city: _ns(j['city']), state: _ns(j['state']), postalCode: _ns(j['postalCode']), country: _ns(j['country']))
      : const Address();
}

/// The signed-in customer, as /api/mobile/auth/me/ tells it.
class Profile {
  const Profile({required this.id, required this.name, this.firstName, this.lastName, this.email, this.phone, this.authProvider = 'EMAIL', this.profileImage, this.hasPassword = true, this.companyName, this.address = const Address(), this.knowsProfile = false});

  final String id;
  final String name;
  final String? firstName, lastName, email, phone, profileImage, companyName;
  final String authProvider;
  final bool hasPassword;
  final Address address;

  /// The website answers with the company and address only once its newest routes are live.
  final bool knowsProfile;

  String get first => (firstName ?? name.split(' ').first).trim();

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: _s(j['id']),
        name: _s(j['name']),
        firstName: _ns(j['firstName']),
        lastName: _ns(j['lastName']),
        email: _ns(j['email']),
        phone: _ns(j['phone']),
        authProvider: _s(j['authProvider']),
        profileImage: _ns(j['profileImage']),
        hasPassword: j['hasPassword'] is bool ? j['hasPassword'] as bool : !_s(j['authProvider']).startsWith('GOOGLE'),
        companyName: _ns(j['companyName']),
        address: Address.fromJson(j['address']),
        knowsProfile: j.containsKey('address'),
      );
}

/// A row of My Inquiries (/api/account/inquiries/: the website's and the app's, merged).
class InquiryRow {
  const InquiryRow({required this.id, required this.productName, this.productId, this.productImage, this.quantity = 0, this.status = 'PENDING', this.label = 'Received', this.message = '', this.note, this.customerNote, this.createdAt, this.statusChangedAt});
  final String id;
  final int? productId;
  final String productName;
  final String? productImage;
  final int quantity;
  final String status, label, message;
  final String? note, customerNote;
  final DateTime? createdAt, statusChangedAt;

  factory InquiryRow.fromJson(Map<String, dynamic> j) => InquiryRow(
        id: '${j['source'] ?? ''}-${j['id']}',
        productId: j['productId'] == null ? null : _i(j['productId']),
        productName: _s(j['productName']),
        productImage: _ns(j['productImage']),
        quantity: _i(j['requestedMOQ']),
        status: _s(j['status']).isEmpty ? 'PENDING' : _s(j['status']),
        label: _s(j['label']).isEmpty ? 'Received' : _s(j['label']),
        message: _s(j['message']),
        note: _ns(j['note']),
        customerNote: _ns(j['customerNote']),
        createdAt: DateTime.tryParse('${j['createdAt']}'),
        statusChangedAt: DateTime.tryParse('${j['statusChangedAt']}'),
      );
}

class Shipment {
  const Shipment({required this.reference, this.createdAt, this.commodity = '', this.mode = '', this.from = '', this.to = '', this.cbm = '', this.weightKg = ''});
  final String reference, commodity, mode, from, to, cbm, weightKg;
  final DateTime? createdAt;
  factory Shipment.fromJson(Map<String, dynamic> j) => Shipment(
        reference: _s(j['referenceNo']),
        createdAt: DateTime.tryParse('${j['createdAt']}'),
        commodity: _s(j['commodity']),
        mode: [_shipWords[_s(j['mode'])] ?? _s(j['mode']), _shipWords[_s(j['method'])] ?? _s(j['method'])].where((s) => s.isNotEmpty).join(' · '),
        from: _s(j['portOfLoading']),
        to: _s(j['portOfDischarge']),
        cbm: _s(j['cbm']),
        weightKg: _s(j['weightKg']),
      );
}

/// A freight request's mode and method in the website's words (lib/shipment-inquiry.ts modeLabel, methodLabel), not
/// its stored codes: "Sea · LCL", never "SEA · LCL".
const _shipWords = {'SEA': 'Sea', 'AIR': 'Air', 'FCL': 'FCL', 'LCL': 'LCL', 'AIR_FREIGHT': 'Air Freight'};

/// A category the search box turns through (/api/search/popular/).
class Hint {
  const Hint(this.id, this.name, this.image);
  final String id, name;
  final String? image;
  factory Hint.fromJson(Map<String, dynamic> j) => Hint(_s(j['id']), _s(j['name']), _ns(j['image']));
}

/// Every real category by its id (promoted copies left out, so a parent is the parent itself).
Map<String, CategoryNode> indexTree(List<CategoryNode> roots) {
  final out = <String, CategoryNode>{};
  void walk(List<CategoryNode> nodes) {
    for (final n in nodes) {
      if (n.promotedCopy) continue;
      out[n.id] = n;
      walk(n.children);
    }
  }

  walk(roots);
  return out;
}

/// The website's categoryLabel (src/lib/searchIntent.ts), the same rule in brief: a category whose name says only
/// how its things look ("Solid", "3D", "Men's Long-Sleeved", all under T-Shirts; "Leather & Suede" under Outerwear &
/// Jackets) takes the garment from its parent's name, "Solid T-Shirts"; anything else keeps its own name.
String categoryLabel(String name, String? parentName) {
  if (parentName == null) return name;
  final own = _nameTokens(name);
  final looksOnly = own.isNotEmpty &&
      own.every((w) {
        final s = _stem(w);
        return _digit.hasMatch(s) || _attribute.contains(s) || _audience.contains(s) || _decorative.contains(s) || _detail.contains(s) || _looks.contains(s);
      });
  if (!looksOnly) return name;
  for (final part in parentName.split(RegExp(r'\s*(?:&|,|\band\b)\s*', caseSensitive: false))) {
    final t = _nameTokens(part.trim());
    if (t.isNotEmpty && _garment.contains(_stem(t.last))) return '$name ${part.trim()}';
  }
  return name;
}

final _digit = RegExp(r'\d');
// Curly quotes and the backtick, as the website's normalizeText makes them plain.
final _quotes = RegExp('[${String.fromCharCodes(const [0x2018, 0x2019, 0x60])}]');

List<String> _nameTokens(String name) => name
    .toLowerCase()
    .replaceAll(_quotes, "'")
    .replaceAll(RegExp(r't[- ]?shirt'), 'tshirt')
    .replaceAllMapped(RegExp(r"(\w)'s\b"), (m) => m[1]!)
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => _sameAs[w] ?? w)
    .where((w) => !_stop.contains(w) && (w.length >= 2 || _digit.hasMatch(w)))
    .toList();

String _stem(String word) {
  final w = word.replaceFirst(RegExp(r"'s$|s'$"), '');
  if (w.length <= 3 || _whole.contains(w)) return w;
  if (w == 'knives') return 'knife';
  if (w == 'kids') return 'kids';
  if (w.endsWith('ies') && w.length > 4) return '${w.substring(0, w.length - 3)}y';
  if (RegExp(r'(ss|x|ch|sh|z)es$').hasMatch(w)) return w.substring(0, w.length - 2);
  if (RegExp(r'[^aeiou]ves$').hasMatch(w) || RegExp(r'[aeo]lves$').hasMatch(w)) return '${w.substring(0, w.length - 3)}f';
  if (RegExp(r'[^su]s$').hasMatch(w)) return w.substring(0, w.length - 1);
  return w;
}

const _stop = {'the', 'a', 'an', 'and', 'or', 'of', 'to', 'in', 'on', 'at', 'by', 'for', 'with', 'without', 'from'};
const _whole = {'glasses', 'sunglasses', 'pants', 'jeans', 'shorts', 'earbuds', 'sneakers', 'slippers', 'clothes', 'headphones', 'earphones', 'hoodies', 'sweatshirts', 'flipflops', 'leggings', 'trousers'};
const _sameAs = {'tshirts': 'tshirt', 'mens': 'men', 'man': 'men', 'male': 'men', 'womens': 'women', 'woman': 'women', 'female': 'women', 'ladies': 'women', 'lady': 'women'};
const _audience = {'men', 'women', 'unisex', 'adult', 'man', 'woman', 'lady'};
const _decorative = {'fashion', 'casual', 'style', 'stylish', 'trendy', 'classic', 'hot', 'popular', 'cute', 'simple', 'elegant', 'luxury', 'premium', 'creative', 'basic', 'lovers'};
const _looks = {'geometric', 'cartoon', 'letter', 'abstract', 'camouflage', 'camo', 'genuine', 'real'};
const _attribute = {
  'red', 'blue', 'black', 'white', 'green', 'yellow', 'pink', 'purple', 'gold', 'golden', 'silver', 'brown', 'grey', 'gray', //
  'orange', 'beige', 'navy', 'multicolor', 'colorful', 'transparent', 'clear', 'leather', 'cotton', 'silk', 'wool', 'woolen',
  'wooden', 'wood', 'metal', 'steel', 'stainless', 'plastic', 'glass', 'ceramic', 'bamboo', 'denim', 'linen', 'velvet', 'nylon',
  'rubber', 'aluminium', 'aluminum', 'copper', 'brass', 'small', 'large', 'big', 'mini', 'long', 'short', 'xl', 'xxl', 'plus',
  'size', 'year', 'years', 'yr', 'yrs', 'month', 'months', 'floral', 'striped', 'plaid', 'polka', 'dotted', 'leopard',
  'sleeveless', 'strapless', 'backless', 'oversized', 'slim', 'loose', 'fitted', 'cropped', 'straw', 'woven', 'knit', 'knitted',
  'lace', 'mesh', 'suede', 'canva', 'fleece', 'padded', 'quilted', 'faux', 'pu', 'satin', 'chiffon', 'polyester', 'acrylic',
  'cream', 'ivory', 'khaki', 'maroon', 'burgundy', 'teal', 'turquoise', 'olive', 'camel', 'charcoal', 'coral', 'mint',
  'lavender', 'nude', 'neon', 'pastel', 'matte', 'glossy', 'metallic', 'dark',
};
// The website's DETAIL and GARMENT sets, already stemmed as it stems them.
const _detail = {
  'button', 'buttoned', 'down', 'up', 'collar', 'collared', 'lapel', 'pocket', 'zip', 'zipper', 'zipped', 'hood', 'hooded', //
  'crew', 'neck', 'sleeve', 'sleeved', 'cuff', 'cuffed', 'pleat', 'pleated', 'ruffle', 'ruffled', 'drawstring', 'graphic',
  'print', 'printed', 'plain', 'solid', 'check', 'checked', 'checkered', 'embroidered', 'ripped', 'distressed', 'formal',
  'fit', 'waist', 'waisted', 'front',
};
const _garment = {
  'shirt', 'tshirt', 'blouse', 'top', 'polo', 'dress', 'skirt', 'jacket', 'coat', 'blazer', 'suit', 'vest', 'waistcoat', //
  'hoodies', 'hoodie', 'sweater', 'cardigan', 'sweatshirts', 'sweatshirt', 'pants', 'trouser', 'trousers', 'jeans', 'shorts',
  'legging', 'leggings', 'jumpsuit', 'romper', 'overall', 'gown', 'kurta', 'kurti', 'abaya', 'jersey', 'pajama', 'pyjama',
  'robe', 'tracksuit', 'parka', 'windbreaker', 'bodysuit', 'camisole', 'uniform',
};
