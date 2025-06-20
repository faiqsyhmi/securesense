import 'package:google_maps_flutter/google_maps_flutter.dart';

class Place {
  final String id;
  final String name;
  final LatLng location;
  final String? description;
  final double geofenceRadius; // Default provided if not set

  Place({
    required this.id,
    required this.name,
    required this.location,
    this.description,
    this.geofenceRadius = 300.0,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'placeName': name,
      'description': description,
      'latitude': location.latitude,
      'longitude': location.longitude,
      'geofenceRadius': geofenceRadius,
    };
  }

  factory Place.fromJson(Map<String, dynamic> json) {
    return Place(
      id: json['id'] ?? '',
      name: json['placeName'] ?? 'Unnamed Place',
      description: json['description'],
      geofenceRadius: (json['geofenceRadius'] != null)
          ? (json['geofenceRadius'] as num).toDouble()
          : 200.0,
      location: LatLng(
        (json['latitude'] ?? 0.0).toDouble(),
        (json['longitude'] ?? 0.0).toDouble(),
      ),
    );
  }
}
