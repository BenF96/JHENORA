import '../core/constants.dart';
import '../core/one_time.dart';

/// A row of the `organizations` table.
class Organization {
  String? id;
  String name;
  String? description;
  String? leaderId;
  String? leaderName;
  String? department;
  String? imageUrl;
  String status;
  int createdAt;

  Organization({
    this.id,
    required this.name,
    this.description,
    this.leaderId,
    this.leaderName,
    this.department,
    this.imageUrl,
    this.status = Status.pending,
    this.createdAt = 0,
  });

  bool get isApproved => status == Status.approved;
  bool get hasLeader => leaderId != null && leaderId!.isNotEmpty;

  factory Organization.fromJson(Map<String, dynamic> j) => Organization(
        id: asString(j['id']),
        name: asString(j['name']) ?? '',
        description: asString(j['description']),
        leaderId: asString(j['leader_id']),
        leaderName: asString(j['leader_name']),
        department: asString(j['department']),
        imageUrl: asString(j['image_url']),
        status: asString(j['status']) ?? Status.pending,
        createdAt: asInt(j['created_at']),
      );

  Map<String, Object?> toJson() => withoutNulls({
        'id': id,
        'name': name,
        'description': description,
        // An empty leader id would fail the uuid column; omit it instead.
        'leader_id': (leaderId?.isEmpty ?? true) ? null : leaderId,
        'leader_name': leaderName,
        'department': department,
        'image_url': imageUrl,
        'status': status,
        'created_at': createdAt,
      });

  /// Fields an edit may change. A removed leader is sent as JSON null so the uuid column is
  /// actually cleared (the Java app sent "" here, which Postgres rejects for a uuid).
  Map<String, Object?> toPatch() => {
        'name': name,
        if (description != null) 'description': description,
        'leader_id': (leaderId?.isEmpty ?? true) ? null : leaderId,
        'leader_name': leaderName ?? '',
        if (imageUrl != null) 'image_url': imageUrl,
        'status': status,
        if (department != null) 'department': department,
      };
}
