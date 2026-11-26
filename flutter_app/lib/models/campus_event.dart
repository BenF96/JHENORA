import '../core/constants.dart';
import '../core/one_time.dart';

/// A row of the `events` table. Named `CampusEvent` to avoid clashing with Dart/Flutter's
/// many `Event` types.
class CampusEvent {
  String? id;
  String title;
  String? what;
  String? who;
  String? when;
  String? where;
  String? why;
  String? registrationLink;
  String? imageUrl;
  String? authorId;
  String? authorName;
  String? authorRole;
  String? department;
  String visibility;
  String status;
  String? category;
  String? rejectionReason;
  String? approvedBy;
  int startDate;
  int endDate;
  int createdAt;
  int updatedAt;
  int approvedAt;

  CampusEvent({
    this.id,
    required this.title,
    this.what,
    this.who,
    this.when,
    this.where,
    this.why,
    this.registrationLink,
    this.imageUrl,
    this.authorId,
    this.authorName,
    this.authorRole,
    this.department,
    this.visibility = PostVisibility.general,
    this.status = Status.pending,
    this.category,
    this.rejectionReason,
    this.approvedBy,
    this.startDate = 0,
    this.endDate = 0,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.approvedAt = 0,
  });

  factory CampusEvent.draft({String? authorId, String? authorName, String? authorRole}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return CampusEvent(
      title: '',
      authorId: authorId,
      authorName: authorName,
      authorRole: authorRole,
      createdAt: now,
      updatedAt: now,
    );
  }

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  bool get isPending => status == Status.pending;
  bool get isApproved => status == Status.approved;
  bool get isRejected => status == Status.rejected;
  bool get isUpcoming => startDate > _now;
  bool get isOngoing {
    final now = _now;
    return startDate <= now && (endDate == 0 || endDate >= now);
  }

  bool get isPast => endDate > 0 && endDate < _now;

  factory CampusEvent.fromJson(Map<String, dynamic> j) => CampusEvent(
        id: asString(j['id']),
        title: asString(j['title']) ?? '',
        what: asString(j['what']),
        who: asString(j['who']),
        when: asString(j['when_info']),
        where: asString(j['where_info']),
        why: asString(j['why']),
        registrationLink: asString(j['registration_link']),
        imageUrl: asString(j['image_url']),
        authorId: asString(j['author_id']),
        authorName: asString(j['author_name']),
        authorRole: asString(j['author_role']),
        department: asString(j['department']),
        visibility: asString(j['visibility']) ?? PostVisibility.general,
        status: asString(j['status']) ?? Status.pending,
        category: asString(j['category']),
        rejectionReason: asString(j['rejection_reason']),
        approvedBy: asString(j['approved_by']),
        startDate: asInt(j['start_date']),
        endDate: asInt(j['end_date']),
        createdAt: asInt(j['created_at']),
        updatedAt: asInt(j['updated_at']),
        approvedAt: asInt(j['approved_at']),
      );

  Map<String, Object?> toJson() => withoutNulls({
        'id': id,
        'title': title,
        'what': what,
        'who': who,
        'when_info': when,
        'where_info': where,
        'why': why,
        'registration_link': registrationLink,
        'image_url': imageUrl,
        'author_id': authorId,
        'author_name': authorName,
        'author_role': authorRole,
        'department': department,
        'visibility': visibility,
        'status': status,
        'category': category,
        'rejection_reason': rejectionReason,
        'approved_by': approvedBy,
        'start_date': startDate,
        'end_date': endDate,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'approved_at': approvedAt,
      });

  /// Fields an edit may change (same set as `buildEventPatch` in the Java app).
  Map<String, Object?> toPatch() => withoutNulls({
        'title': title,
        'what': what,
        'who': who,
        'when_info': when,
        'where_info': where,
        'why': why,
        'registration_link': registrationLink,
        'image_url': imageUrl,
        'visibility': visibility,
        'department': department,
        'status': status,
        'start_date': startDate,
        'end_date': endDate,
      });
}
