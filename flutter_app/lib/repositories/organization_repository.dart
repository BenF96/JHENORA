import '../core/constants.dart';
import '../models/organization.dart';
import '../network/supabase_client.dart';
import 'base_repository.dart';

/// Organizations CRUD (admin-only at the database layer), ported from `OrganizationRepository.java`.
class OrganizationRepository extends BaseRepository {
  OrganizationRepository({super.client, super.session, super.cache});

  static const _table = Tables.organizations;

  Future<void> create(Organization org) async {
    org.id = newId();
    try {
      await client.insert(_table, org.toJson());
    } on ApiException catch (e) {
      throw ApiException('Failed to create organization: ${e.message}');
    }
    logAudit(session.userId, session.userName, AuditAction.create, AuditTarget.organization, org.id,
        'Organization created: ${org.name}');
  }

  Future<void> update(Organization org) async {
    try {
      await client.patch(_table, {'id': 'eq.${org.id}'}, org.toPatch());
    } on ApiException catch (e) {
      throw ApiException('Update failed: ${e.message}');
    }
    logAudit(session.userId, session.userName, AuditAction.update, AuditTarget.organization, org.id,
        'Organization updated: ${org.name}');
  }

  Future<void> delete(String id) async {
    try {
      await client.delete(_table, {'id': 'eq.$id'});
    } on ApiException {
      throw const ApiException('Delete failed');
    }
    logAudit(session.userId, session.userName, AuditAction.delete, AuditTarget.organization, id, 'Organization deleted');
  }

  Future<void> approve(String id) async {
    try {
      await client.patch(_table, {'id': 'eq.$id'}, {'status': Status.approved});
    } on ApiException {
      throw const ApiException('Approval failed');
    }
    logAudit(session.userId, session.userName, AuditAction.approve, AuditTarget.organization, id, 'Organization approved');
  }

  Future<List<Organization>> fetchAllOrganizations() async =>
      (await fetchAll(_table, {'order': 'created_at.asc'})).map(Organization.fromJson).toList();
}
