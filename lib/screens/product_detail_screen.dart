import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../models/catalogue.dart';
import '../services/api_service.dart';
import '../theme.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product initialProduct;

  const ProductDetailScreen({super.key, required this.initialProduct});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final ApiService _apiService = ApiService();
  Product? _fullProduct;
  bool _isLoading = true;
  String? _error;
  int _currentImageIndex = 0;

  @override
  void initState() {
    super.initState();
    _fetchDetails();
  }

  Future<void> _fetchDetails() async {
    try {
      final product = await _apiService.fetchProductDetails(
        widget.initialProduct.id,
      );
      setState(() {
        _fullProduct = product;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final product = _fullProduct ?? widget.initialProduct;
    final hasImages =
        product.allImages != null && product.allImages!.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(product.name, style: const TextStyle(color: AppColors.ink)),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image Gallery
            SizedBox(
              height: 300,
              child: Stack(
                children: [
                  if (hasImages)
                    PageView.builder(
                      itemCount: product.allImages!.length,
                      onPageChanged: (index) {
                        setState(() {
                          _currentImageIndex = index;
                        });
                      },
                      itemBuilder: (context, index) {
                        return Hero(
                          tag: index == 0
                              ? 'product-image-${product.id}'
                              : 'product-image-${product.id}-$index',
                          child: Image.network(
                            product.allImages![index],
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.broken_image,
                                  size: 64,
                                  color: AppColors.inkMuted,
                                ),
                          ),
                        );
                      },
                    )
                  else
                    Hero(
                      tag: 'product-image-${product.id}',
                      child: product.imageUrl != null
                          ? Image.network(
                              product.imageUrl!,
                              fit: BoxFit.contain,
                              width: double.infinity,
                              height: double.infinity,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(
                                    Icons.broken_image,
                                    size: 64,
                                    color: AppColors.inkMuted,
                                  ),
                            )
                          : const Center(
                              child: Icon(
                                Icons.image,
                                size: 64,
                                color: AppColors.inkMuted,
                              ),
                            ),
                    ),

                  // Dots indicator
                  if (hasImages && product.allImages!.length > 1)
                    Positioned(
                      bottom: 10,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          product.allImages!.length,
                          (index) => Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _currentImageIndex == index
                                  ? AppColors.brandDeep
                                  : Colors.grey.withOpacity(0.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.category.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      color: AppColors.brandDeep,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    product.name,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 24),

                  const Divider(),
                  const SizedBox(height: 16),

                  const Text(
                    'Product Details',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else if (_error != null)
                    Center(
                      child: Column(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.red),
                          const SizedBox(height: 8),
                          Text(
                            'Failed to load details: $_error',
                            textAlign: TextAlign.center,
                          ),
                          TextButton(
                            onPressed: _fetchDetails,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  else if (product.description != null &&
                      product.description!.isNotEmpty)
                    HtmlWidget(
                      product.description!,
                      textStyle: const TextStyle(
                        fontSize: 15,
                        color: AppColors.inkMuted,
                        height: 1.5,
                      ),
                      // Configure custom styles for HTML tags if needed
                      customStylesBuilder: (element) {
                        if (element.classes.contains('foo')) {
                          return {'color': 'red'};
                        }
                        return null;
                      },
                    )
                  else
                    const Text(
                      'No detailed description available for this product.',
                      style: TextStyle(color: AppColors.inkMuted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
