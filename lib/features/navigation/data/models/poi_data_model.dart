class PoiModel {
  const PoiModel({
    required this.id,
    required this.name,
    required this.distance,
    required this.rating,
    required this.category,
    required this.description,
    required this.lat,
    required this.lng,
  });

  final String id;
  final String name;
  final double distance;
  final double rating;
  final String category;
  final String description;
  final double lat;
  final double lng;
}

const List<PoiModel> kIstanbulPois = [
  PoiModel(
    id: '1',
    name: 'Hagia Sophia',
    distance: 0.4,
    rating: 4.8,
    category: 'Landmark',
    description: 'Historic mosque and museum in the heart of Sultanahmet.',
    lat: 41.0086,
    lng: 28.9802,
  ),
  PoiModel(
    id: '2',
    name: 'Blue Mosque',
    distance: 0.6,
    rating: 4.8,
    category: 'Mosque',
    description: 'Iconic Ottoman-era mosque known for blue Iznik tiles.',
    lat: 41.0054,
    lng: 28.9768,
  ),
  PoiModel(
    id: '3',
    name: 'Grand Bazaar',
    distance: 1.3,
    rating: 4.6,
    category: 'Market',
    description: 'Vibrant historic bazaar with thousands of local shops.',
    lat: 41.0107,
    lng: 28.9680,
  ),
  PoiModel(
    id: '4',
    name: 'Galata Tower',
    distance: 2.4,
    rating: 4.6,
    category: 'Tower',
    description: 'Medieval stone tower with panoramic Bosphorus views.',
    lat: 41.0256,
    lng: 28.9741,
  ),
  PoiModel(
    id: '5',
    name: 'Dolmabahce Palace',
    distance: 4.1,
    rating: 4.7,
    category: 'Palace',
    description: '19th-century waterfront palace on the Bosphorus.',
    lat: 41.0392,
    lng: 29.0007,
  ),
  PoiModel(
    id: '6',
    name: 'Ortakoy Mosque',
    distance: 5.3,
    rating: 4.7,
    category: 'Mosque',
    description: 'Scenic mosque by the Bosphorus Bridge in Ortakoy.',
    lat: 41.0474,
    lng: 29.0279,
  ),
];
