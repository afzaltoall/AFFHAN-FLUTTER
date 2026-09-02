/// Company facts, kept in one place.
///
/// Every figure and phone number here is taken from the website's
/// `src/lib/brand.ts`, which is the single source of truth for AFFHAN's name,
/// address and phone across the site, its schema.org markup and its Google
/// Business Profiles. Divergence here would show up as inconsistent NAP data,
/// which is the thing that quietly damages local search rankings.
library;

class Office {
  const Office({
    required this.city,
    required this.country,
    required this.phone,
    this.note,
  });

  final String city;
  final String country;
  final String phone;
  final String? note;
}

const kFoundedYear = 2000;
const kContactEmail = 'info@affhan.com';
const kHeadOfficeLandline = '044-4743 2777';
const kHeadOfficeAddress =
    'No.69/46, Appavoo Tower, West Madha Church Road,\n'
    'Near Harbour Gate No. 3, Royapuram, Chennai 600 013,\n'
    'Tamil Nadu, India';

/// Seven offices. The About copy says seven and the list must agree — the
/// website's careers page once said six and quietly dropped Paris.
const kOffices = <Office>[
  Office(
    city: 'Chennai',
    country: 'India',
    phone: '+91 90920 09044',
    note: 'Head office',
  ),
  Office(
    city: 'Guangzhou',
    country: 'China',
    phone: '+91 90920 09044',
    note: 'Sourcing and inspection',
  ),
  Office(city: 'Dubai', country: 'UAE', phone: '+971 54 406 5867'),
  Office(city: 'London', country: 'United Kingdom', phone: '+44 7815 098806'),
  Office(city: 'Singapore', country: 'Singapore', phone: '+65 6296 0279'),
  Office(city: 'Melaka', country: 'Malaysia', phone: '+60 11 5672 6242'),
  Office(city: 'Paris', country: 'France', phone: '+91 90920 09044'),
];

/// What the company actually does, in the order the website presents it.
const kServices = <(String, String)>[
  ('Manufacturing, Sourcing & Supply',
      'Find the factory, and prove it actually makes the thing.'),
  ('Supplier verification & QC',
      'Inspected in the supplier\'s building, while a fault is still theirs.'),
  ('Sea, air & rail freight',
      'Priced side by side, rather than one quoted at you.'),
  ('Door-to-door freight',
      'Collected at the factory, delivered to your address.'),
  ('Customs clearance',
      'Filed at both ends, not handed back to you.'),
  ('NVOCC & global stocking',
      'Our own bills of lading, and somewhere to hold stock.'),
];
