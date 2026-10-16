import 'package:affhan_app/models.dart';
import 'package:flutter_test/flutter_test.dart';

// The website's own examples for categoryLabel (src/lib/searchIntent.ts), and names that must stay as they are.
void main() {
  test('a name that says only how its things look takes the garment from its parent', () {
    expect(categoryLabel('Solid', 'T-Shirts'), 'Solid T-Shirts');
    expect(categoryLabel('Print', 'T-Shirts'), 'Print T-Shirts');
    expect(categoryLabel('Striped', 'T-Shirts'), 'Striped T-Shirts');
    expect(categoryLabel('3D', 'T-Shirts'), '3D T-Shirts');
    expect(categoryLabel("Men's Long-Sleeved", 'T-Shirts'), "Men's Long-Sleeved T-Shirts");
    expect(categoryLabel('Leather & Suede', 'Outerwear & Jackets'), 'Leather & Suede Jackets');
  });

  test('a name that says what its things are keeps it', () {
    expect(categoryLabel('Lace', 'Arts, Crafts & Sewing'), 'Lace');
    expect(categoryLabel('Fedoras', "Men's Hats"), 'Fedoras');
    expect(categoryLabel('Home Office Storage', 'Storage & Organization'), 'Home Office Storage');
    expect(categoryLabel("Women's Short-Sleeved Shirts", "Women's Tops"), "Women's Short-Sleeved Shirts");
    expect(categoryLabel('Solid', null), 'Solid');
  });
}
