package com.campus.campusmate.api;

import com.campus.campusmate.api.dto.CreateAccountResponse;
import com.campus.campusmate.api.dto.CreateDisplayAccountRequest;
import com.campus.campusmate.api.dto.CreateStaffAccountRequest;
import com.campus.campusmate.api.dto.DeleteUserRequest;
import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.AuditLog;
import com.campus.campusmate.models.Department;
import com.campus.campusmate.models.Event;
import com.campus.campusmate.models.Organization;
import com.campus.campusmate.models.PostView;
import com.campus.campusmate.models.User;
import com.campus.campusmate.models.UserActivity;

import java.util.List;
import java.util.Map;

import retrofit2.Call;
import retrofit2.http.Body;
import retrofit2.http.DELETE;
import retrofit2.http.GET;
import retrofit2.http.Header;
import retrofit2.http.PATCH;
import retrofit2.http.POST;
import retrofit2.http.Query;
import retrofit2.http.QueryMap;

public interface SupabaseApi {

    /** Post columns plus the server-computed {@code view_count} (see supabase/migrations/20261218000002_add_post_views.sql). */
    String SELECT_POSTS_WITH_VIEWS = "*,view_count";

    // Announcements
    @GET("rest/v1/announcements")
    Call<List<Announcement>> getAnnouncements(
            @Query("select") String select,
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    @POST("rest/v1/announcements")
    Call<Void> insertAnnouncement(
            @Body Announcement announcement,
            @Header("Prefer") String prefer);

    @PATCH("rest/v1/announcements")
    Call<Void> patchAnnouncement(
            @QueryMap Map<String, String> filters,
            @Body Map<String, Object> fields,
            @Header("Prefer") String prefer);

    @DELETE("rest/v1/announcements")
    Call<Void> deleteAnnouncement(@QueryMap Map<String, String> filters);

    // Events
    @GET("rest/v1/events")
    Call<List<Event>> getEvents(
            @Query("select") String select,
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    @POST("rest/v1/events")
    Call<Void> insertEvent(
            @Body Event event,
            @Header("Prefer") String prefer);

    @PATCH("rest/v1/events")
    Call<Void> patchEvent(
            @QueryMap Map<String, String> filters,
            @Body Map<String, Object> fields,
            @Header("Prefer") String prefer);

    @DELETE("rest/v1/events")
    Call<Void> deleteEvent(@QueryMap Map<String, String> filters);

    /**
     * Records that the signed-in user viewed a post and returns its view count, or null when
     * the post isn't approved or visible to them. {@code post_type}: "announcement" / "event".
     */
    @POST("rest/v1/rpc/record_post_view")
    Call<Long> recordPostView(@Body Map<String, Object> params);

    /**
     * Viewers of posts ({@code post_views}); readable in full by admins only (RLS). Pass a
     * {@code select} that embeds {@code users(...)} to get each viewer's profile.
     */
    @GET("rest/v1/post_views")
    Call<List<PostView>> getPostViews(
            @Query("select") String select,
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    /** Activity log (admins only, RLS). Embed {@code users!inner(...)} to filter by person. */
    @GET("rest/v1/user_activity")
    Call<List<UserActivity>> getUserActivity(
            @Query("select") String select,
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    /** Whether no account uses a student ID number yet: body {@code {"p_number": "YYYY-CAJ-XXX"}}. */
    @POST("rest/v1/rpc/is_student_id_available")
    Call<Boolean> isStudentIdAvailable(@Body Map<String, Object> params);

    /** Logs the caller's login/logout: body {@code {"p_action": "login"|"logout"}}. */
    @POST("rest/v1/rpc/log_activity")
    Call<Void> logActivity(@Body Map<String, Object> params);

    /** {@link #logActivity} with an explicit token, for logging out after the session is cleared. */
    @POST("rest/v1/rpc/log_activity")
    Call<Void> logActivityAs(@Header("Authorization") String authorization,
                             @Body Map<String, Object> params);

    // Users
    @GET("rest/v1/users")
    Call<List<User>> getUsers(@QueryMap Map<String, String> filters);

    /** Range-header'd variant of {@link #getUsers}, used for chunked bulk fetches. */
    @GET("rest/v1/users")
    Call<List<User>> getUsersPaged(
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    @POST("rest/v1/users")
    Call<Void> insertUser(
            @Body User user,
            @Header("Prefer") String prefer);

    @POST("rest/v1/users")
    Call<Void> insertUserMap(
            @Body Map<String, Object> userData,
            @Header("Prefer") String prefer);

    @PATCH("rest/v1/users")
    Call<Void> patchUser(
            @QueryMap Map<String, String> filters,
            @Body Map<String, Object> fields,
            @Header("Prefer") String prefer);

    @PATCH("rest/v1/users")
    Call<Void> patchUserMap(
            @QueryMap Map<String, String> filters,
            @Body Map<String, Object> fields,
            @Header("Prefer") String prefer);

    // Organizations
    @GET("rest/v1/organizations")
    Call<List<Organization>> getOrganizations(@QueryMap Map<String, String> filters);

    /** Range-header'd variant of {@link #getOrganizations}, used for chunked bulk fetches. */
    @GET("rest/v1/organizations")
    Call<List<Organization>> getOrganizationsPaged(
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    @POST("rest/v1/organizations")
    Call<Void> insertOrganization(
            @Body Organization organization,
            @Header("Prefer") String prefer);

    @PATCH("rest/v1/organizations")
    Call<Void> patchOrganization(
            @QueryMap Map<String, String> filters,
            @Body Map<String, Object> fields,
            @Header("Prefer") String prefer);

    @DELETE("rest/v1/organizations")
    Call<Void> deleteOrganization(@QueryMap Map<String, String> filters);

    // Departments
    @GET("rest/v1/departments")
    Call<List<Department>> getDepartments(@QueryMap Map<String, String> filters);

    @PATCH("rest/v1/departments")
    Call<Void> patchDepartment(
            @QueryMap Map<String, String> filters,
            @Body Map<String, Object> fields,
            @Header("Prefer") String prefer);

    // Audit logs
    @POST("rest/v1/audit_logs")
    Call<Void> insertAuditLog(
            @Body AuditLog log,
            @Header("Prefer") String prefer);

    /** Audit log entries (admins only, RLS), e.g. the approval history. */
    @GET("rest/v1/audit_logs")
    Call<List<AuditLog>> getAuditLogs(
            @Query("select") String select,
            @QueryMap Map<String, String> filters,
            @Header("Range") String range);

    // Edge Functions
    @POST("functions/v1/create-display-account")
    Call<CreateAccountResponse> createDisplayAccount(@Body CreateDisplayAccountRequest request);

    /** Admin-only; see supabase/functions/create-staff-account. Creates an approved staff login. */
    @POST("functions/v1/create-staff-account")
    Call<CreateAccountResponse> createStaffAccount(@Body CreateStaffAccountRequest request);

    /** Admin-only; see supabase/functions/delete-user. Deletes the auth login and cascades. */
    @POST("functions/v1/delete-user")
    Call<CreateAccountResponse> deleteUser(@Body DeleteUserRequest request);
}
