import 'package:affhan_app/core/description.dart';
import 'package:flutter_test/flutter_test.dart';

// EPROLO's two layouts (a paragraph per attribute, and attribute tables), its size charts, its pictures, and the
// owner's two products of 2026-10-16: the Christmas building blocks and the music box.
void main() {
  test('one paragraph per attribute; prose kept; pictures once each', () {
    const html = '<p><span style="color: rgb(153, 153, 153)"></span></p>'
        '<p><span style="font-size: 20px;">Main Fabric Composition: Polyester</span></p><p><br/></p>'
        '<p><span>Skirt Length 124cm&nbsp; &nbsp; Bust 68-120cm&nbsp; Sleeve Length 58cm</span></p>'
        '<p><img class="desc-img-loaded" src="https://cbu01.alicdn.com/img/ibank/a.jpg?__r__=1" alt="x"/></p>'
        '<p>&nbsp;</p><p><img src="https://cbu01.alicdn.com/img/ibank/a.jpg?__r__=1"/></p>'
        '<p><img src="//cbu01.alicdn.com/img/ibank/b.jpg"/></p>';
    final d = parseDescription(html);
    expect(d.specs, [('Main Fabric Composition', 'Polyester')]);
    expect(d.paragraphs, ['Skirt Length 124cm Bust 68-120cm Sleeve Length 58cm']);
    expect(d.images, ['https://cbu01.alicdn.com/img/ibank/a.jpg?__r__=1', 'https://cbu01.alicdn.com/img/ibank/b.jpg']);
    expect(d.sizeChart, isNull);
  });

  test('attribute tables and the size chart', () {
    const html = '<table><tr><td>Fabric:</td><td>Cotton</td></tr><tr><td><img src="https://x.test/1.jpg"></td><td></td></tr>'
        '<tr><td>Fabric</td><td>repeated</td></tr></table>'
        '<table><tr><th>Size</th><th>Bust</th><th>Length</th></tr><tr><td>S</td><td>88</td></tr><tr><td>M</td><td>92</td><td>66</td></tr></table>';
    final d = parseDescription(html);
    expect(d.specs, [('Fabric', 'Cotton')]);
    expect(d.sizeChart!.headers, ['Size', 'Bust', 'Length']);
    expect(d.sizeChart!.rows, [
      ['S', '88', ''],
      ['M', '92', '66'],
    ]);
  });

  test('markup sent as entities never reaches the page', () {
    final d = parseDescription('<p>&lt;p style=&quot;font-size&quot;&gt;Warm and soft for winter&lt;/p&gt;</p>');
    expect(d.paragraphs, ['Warm and soft for winter']);
  });

  test("the building blocks' colour list is an attribute, and its options read short", () {
    const colours = 'Christmas Series [Red Snowman] Color Box, Christmas Series [Christmas Tree] Color Box, Christmas Series [Elk] Color Box, Christmas Series [Santa Claus] Color Box, Christmas Series [Santa Claus] Color Box';
    final d = parseDescription('<p>Material: Plastic/Plastic</p><p>Number of building blocks: 100-200 pieces</p><p>Color: $colours</p>');
    expect(d.specs.map((s) => s.$1), ['Material', 'Number of building blocks', 'Color']);
    expect(optionsOf('Color', d.specs[2].$2), ['Red Snowman', 'Christmas Tree', 'Elk', 'Santa Claus']);
    expect(optionsOf('Material', 'Plastic/Plastic'), isNull);
    expect(optionsOf('Size', 'S, M, L, XL'), ['S', 'M', 'L', 'XL']);
    expect(optionsOf('Size', 'One size'), isNull);
  });

  test('a note is read as prose, not listed as an attribute', () {
    final d = parseDescription('<p>Fabric: Cotton</p><p>Note: The size is measured manually, there is an error of 1-3CM</p>');
    expect(d.specs, [('Fabric', 'Cotton')]);
    expect(d.paragraphs, ['Note: The size is measured manually, there is an error of 1-3CM']);
  });

  test('a sentence with a colon in it stays a sentence', () {
    final d = parseDescription('<p>The music box can be used for both USB and battery purposes, and requires 3 batteries of size 5.</p>');
    expect(d.specs, isEmpty);
    expect(d.paragraphs.single, startsWith('The music box can be used'));
  });
}
