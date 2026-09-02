import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/catalogue.dart';
import '../models/category_tree.dart';
import '../models/image_search.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/product_card.dart';
import 'categories_screen.dart';
import 'tab_back_handler.dart';

/// Search: a sticky search bar with the camera inside it, a horizontal strip of
/// top-level categories, and results underneath.
///
/// The layout follows the reference's structure — magnifier inside the field on
/// the left, camera on the right of that same field, circular category tiles
/// scrolling sideways directly beneath — in AFFHAN's own palette. Nothing about
/// a cart or checkout comes with it: this catalogue quotes, it does not sell.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.backHandler});

  final TabBackHandler? backHandler;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final ImagePicker _picker = ImagePicker();
  Timer? _debounce;

  List<CategoryNode> _roots = const [];

  final List<Product> _results = [];
  String _query = '';
  bool _loading = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;

  /// Ticket guard: a slow early query must not overwrite a faster later one.
  int _requestId = 0;

  // Photo search
  bool _searchingByPhoto = false;
  ImageSearchResult? _photoResult;
  File? _photo;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    widget.backHandler?.onBack = () {
      // A photo result or a query is a state worth backing out of before the
      // shell decides to leave the tab entirely.
      if (_photoResult != null || _photo != null) {
        setState(_clearPhoto);
        return true;
      }
      if (_query.isNotEmpty) {
        _controller.clear();
        _applyQuery('');
        return true;
      }
      return false;
    };
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    widget.backHandler?.onBack = null;
    _debounce?.cancel();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final result = await _api.fetchCategories();
      if (!mounted) return;
      setState(() {
        // Top level only, alphabetical — same order as the Catalog grid.
        _roots = buildCategoryTree(result.categories)
          ..sort((a, b) => a.name.compareTo(b.name));
      });
    } catch (_) {
      // The strip is a shortcut; search still works without it.
    }
  }

  void _clearPhoto() {
    _photoResult = null;
    _photo = null;
    _searchingByPhoto = false;
  }

  void _onChanged(String value) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => _applyQuery(value));
  }

  void _applyQuery(String value) {
    if (_query == value) return;
    setState(() {
      _query = value;
      _results.clear();
      _page = 1;
      _hasMore = true;
      _error = null;
      _clearPhoto();
    });
    if (value.trim().isNotEmpty) _fetch();
  }

  Future<void> _fetch() async {
    if (_query.trim().isEmpty || _loading || !_hasMore) return;

    final requestId = ++_requestId;
    setState(() => _loading = true);
    try {
      final page = await _api.fetchProducts(
        page: _page,
        limit: 40,
        query: _query,
      );
      if (requestId != _requestId || !mounted) return;
      setState(() {
        if (page.isEmpty) {
          _hasMore = false;
        } else {
          _results.addAll(page);
          _page++;
        }
        _loading = false;
      });
    } catch (e) {
      if (requestId != _requestId || !mounted) return;
      setState(() {
        _error = '$e'.replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// The camera control. This is the thing the website cannot do: it opens the
  /// device camera rather than a file picker.
  Future<void> _searchByPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            const Text(
              'Search by photo',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 30),
              child: Text(
                'Point the camera at a sample and we will search the '
                'catalogue for what matches it.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined,
                  color: AppColors.brandDeep),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(sheet, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.brandDeep),
              title: const Text('Choose an existing photo'),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;

    // Capped rather than full resolution: the endpoint takes 5MB and a vision
    // model gains nothing from twelve megapixels, so this is the difference
    // between a fast upload and a rejected one.
    final shot = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (shot == null || !mounted) return;

    setState(() {
      _photo = File(shot.path);
      _photoResult = null;
      _searchingByPhoto = true;
      _error = null;
      _results.clear();
      _query = '';
      _controller.clear();
    });

    try {
      final result = await _api.searchByImage(File(shot.path));
      if (!mounted) return;
      setState(() {
        _photoResult = result;
        _searchingByPhoto = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchingByPhoto = false;
        _error = '$e'.replaceFirst('Exception: ', '');
      });
    }
  }

  void _openCategory(CategoryNode node) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoriesScreen(initialCategoryId: node.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _SearchBar(
              controller: _controller,
              onChanged: _onChanged,
              onSubmitted: (v) {
                _debounce?.cancel();
                _applyQuery(v);
              },
              onCamera: _searchByPhoto,
              onClear: () {
                _controller.clear();
                _applyQuery('');
                setState(_clearPhoto);
              },
            ),
            if (_roots.isNotEmpty)
              _CategoryStrip(roots: _roots, onTap: _openCategory),
            const Divider(height: 1, color: AppColors.cardBorder),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_searchingByPhoto) return const _PhotoSearching();
    if (_photoResult != null || _photo != null) return _buildPhotoResult();

    if (_query.trim().isEmpty) return const _EmptyPrompt();

    if (_results.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_results.isEmpty && _error != null) {
      return _Message(
        icon: Icons.wifi_off,
        title: 'Could not search',
        body: _error!,
        onRetry: _fetch,
      );
    }
    if (_results.isEmpty) {
      return const _Message(
        icon: Icons.search_off,
        title: 'Nothing matched that',
        body: 'A close match is normal — we source to your specification, so '
            'try a broader word.',
      );
    }
    return _grid(_results);
  }

  Widget _buildPhotoResult() {
    final r = _photoResult;
    if (r == null) {
      return _Message(
        icon: Icons.image_not_supported_outlined,
        title: 'Could not read that photo',
        body: _error ?? 'Try a clearer picture of the item itself.',
      );
    }
    if (!r.isProduct || !r.hasMatches) {
      return _Message(
        icon: r.isProduct ? Icons.search_off : Icons.image_search,
        title: r.isProduct ? 'No close match yet' : 'That is not a product',
        body: r.message ??
            'Try a clear photo of the item itself, on a plain background.',
      );
    }
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: AppColors.ground,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Text(
            r.productType != null
                ? 'Matches for "${r.productType}"'
                : 'Matches for your photo',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
        Expanded(child: _grid(r.products)),
      ],
    );
  }

  Widget _grid(List<Product> items) {
    return GridView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.68,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => ProductCard(product: items[i]),
    );
  }
}

/// The search bar: magnifier inside on the left, camera inside on the right.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.onCamera,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onCamera;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.brand, width: 1.4),
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(Icons.search, size: 22, color: AppColors.ink),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 15, color: AppColors.ink),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Search the catalogue',
                  hintStyle:
                      TextStyle(color: AppColors.inkMuted, fontSize: 15),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      icon: const Icon(Icons.close,
                          size: 18, color: AppColors.inkMuted),
                      onPressed: onClear,
                      tooltip: 'Clear',
                      visualDensity: VisualDensity.compact,
                    ),
            ),
            // Inside the same field, as in the reference — not a separate
            // control sitting beside it.
            IconButton(
              icon: const Icon(Icons.photo_camera_outlined,
                  size: 22, color: AppColors.ink),
              onPressed: onCamera,
              tooltip: 'Search by photo',
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// Top-level categories, scrolling sideways under the search bar.
class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({required this.roots, required this.onTap});

  final List<CategoryNode> roots;
  final ValueChanged<CategoryNode> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        // The reference has no visible scrollbar on this strip.
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
        itemCount: roots.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) => _StripItem(
          node: roots[i],
          onTap: () => onTap(roots[i]),
        ),
      ),
    );
  }
}

class _StripItem extends StatelessWidget {
  const _StripItem({required this.node, required this.onTap});

  final CategoryNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        // Fixed width so the labels line up and the row scrolls evenly, the
        // way the reference's strip does.
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.ground,
                border: Border.all(color: AppColors.cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: node.displayThumbnail == null
                  ? const Icon(Icons.category_outlined,
                      size: 18, color: Color(0xFFB6C2C7))
                  : Image.network(
                      node.displayThumbnail!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                          Icons.category_outlined,
                          size: 18,
                          color: Color(0xFFB6C2C7)),
                    ),
            ),
            const SizedBox(height: 5),
            Text(
              node.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyPrompt extends StatelessWidget {
  const _EmptyPrompt();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.travel_explore, size: 46, color: Color(0xFFB6C2C7)),
            SizedBox(height: 14),
            Text(
              'Find what you need to source',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Type a product, pick a category above, or photograph a sample '
              'with the camera in the search bar.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoSearching extends StatelessWidget {
  const _PhotoSearching();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 18),
          Text(
            'Reading your photo…',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Working out what it is, then searching the catalogue.',
            style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 44, color: const Color(0xFFB6C2C7)),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.inkMuted,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brandDeep),
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
