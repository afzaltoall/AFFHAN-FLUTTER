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
        mode: [_s(j['mode']), _s(j['method'])].where((s) => s.isNotEmpty).join(' · '),
        from: _s(j['portOfLoading']),
        to: _s(j['portOfDischarge']),
        cbm: _s(j['cbm']),
        weightKg: _s(j['weightKg']),
      );
}

/// A category the search box turns through (/api/search/popular/).
class Hint {
  const Hint(this.id, this.name, this.image);
  final String id, name;
  final String? image;
  factory Hint.fromJson(Map<String, dynamic> j) => Hint(_s(j['id']), _s(j['name']), _ns(j['image']));
}
