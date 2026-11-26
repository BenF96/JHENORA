import '../core/one_time.dart';

/// A row of the `departments` table.
class Department {
  final String? id;
  final String? name;
  final String? code;
  final String? description;
  final String? colorHex;

  /// Public URL of the department logo; null or empty when there is none.
  final String? logoUrl;
  final int createdAt;

  const Department({
    this.id,
    this.name,
    this.code,
    this.description,
    this.colorHex,
    this.logoUrl,
    this.createdAt = 0,
  });

  bool get hasLogo => logoUrl != null && logoUrl!.isNotEmpty;

  factory Department.fromJson(Map<String, dynamic> j) => Department(
        id: asString(j['id']),
        name: asString(j['name']),
        code: asString(j['code']),
        description: asString(j['description']),
        colorHex: asString(j['color_hex']),
        logoUrl: asString(j['logo_url']),
        createdAt: asInt(j['created_at']),
      );
}
