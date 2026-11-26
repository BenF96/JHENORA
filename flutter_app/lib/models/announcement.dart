import '../core/constants.dart';
import '../core/one_time.dart';

/// A row of the `announcements` table. Mutable like the Java model, since forms edit it in place.
class Announcement {
  String? id;
  String title;
  String? what;
  String? who;

  /// Free-text "when"; set from [eventDate] when one is picked. Column `when_info`.
  String? when;

  /// Column `where_info`.
  String? where;
  String? why;
  String? additionalInfo;
  String? imageUrl;
  String? authorId;
  String? authorName;
  String? authorRole;
  String? department;
  String visibility;
  String status;
  String priority;
  String? category;
  String? rejectionReason;
  String? approvedBy;

  /// Real date/time the announcement is about (0 = unset). Drives Live Display expiry.
  int eventDate;
  int createdAt;
  int updatedAt;
  int approvedAt;

  Announcement({
    this.id,
    required this.title,
    this.what,
    this.who,
    this.when,
    this.where,
    this.why,
    this.additionalInfo,
    this.imageUrl,
    this.authorId,
    this.authorName,
    this.authorRole,
    this.department,
    this.visibility = PostVisibility.general,
    this.status = Status.pending,
    this.priority = Priority.normal,
    this.category,
    this.rejectionReason,
    this.approvedBy,
    this.eventDate = 0,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.approvedAt = 0,
  });

  /// A new pending, normal-priority, general announcement by the given author.
  factory Announcement.draft({String? authorId, String? authorName, String? authorRole}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return Announcement(
      title: '',
      authorId: authorId,
      authorName: authorName,
      authorRole: authorRole,
      createdAt: now,
      updatedAt: now,
    );
  }

  bool get isPending => status == Status.pending;
  bool get isApproved => status == Status.approved;
  bool get isRejected => status == Status.rejected;
  bool get isUrgent => priority == Priority.urgent;
  bool get isHighPriority => priority == Priority.high;
  bool get isGeneralVisibility => visibility == PostVisibility.general;

  /// True once [eventDate] has passed; never true when it is unset.
  bool get isPast => eventDate > 0 && eventDate < DateTime.now().millisecondsSinceEpoch;

  factory Announcement.fromJson(Map<String, dynamic> j) => Announcement(
        id: asString(j['id']),
        title: asString(j['title']) ?? '',
        what: asString(j['what']),
        who: asString(j['who']),
        when: asString(j['when_info']),
        where: asString(j['where_info']),
        why: asString(j['why']),
        additionalInfo: asString(j['additional_info']),
        imageUrl: asString(j['image_url']),
        authorId: asString(j['author_id']),
        authorName: asString(j['author_name']),
        authorRole: asString(j['author_role']),
        department: asString(j['department']),
        visibility: asString(j['visibility']) ?? PostVisibility.general,
        status: asString(j['status']) ?? Status.pending,
        priority: asString(j['priority']) ?? Priority.normal,
        category: asString(j['category']),
        rejectionReason: asString(j['rejection_reason']),
        approvedBy: asString(j['approved_by']),
        eventDate: asInt(j['event_date']),
        createdAt: asInt(j['created_at']),
        updatedAt: asInt(j['updated_at']),
        approvedAt: asInt(j['approved_at']),
      );

  /// Full row, nulls omitted (used for inserts and the offline cache).
  Map<String, Object?> toJson() => withoutNulls({
        'id': id,
        'title': title,
        'what': what,
        'who': who,
        'when_info': when,
        'where_info': where,
        'why': why,
        'additional_info': additionalInfo,
        'image_url': imageUrl,
        'author_id': authorId,
        'author_name': authorName,
        'author_role': authorRole,
        'department': department,
        'visibility': visibility,
        'status': status,
        'priority': priority,
        'category': category,
        'rejection_reason': rejectionReason,
        'approved_by': approvedBy,
        'event_date': eventDate,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'approved_at': approvedAt,
      });

  /// Fields an edit may change (same set as `buildAnnouncementPatch` in the Java app).
  Map<String, Object?> toPatch() => withoutNulls({
        'title': title,
        'what': what,
        'who': who,
        'when_info': when,
        'event_date': eventDate,
        'where_info': where,
        'why': why,
        'additional_info': additionalInfo,
        'image_url': imageUrl,
        'visibility': visibility,
        'department': department,
        'priority': priority,
        'category': category,
        'status': status,
        'updated_at': updatedAt,
      });
}
