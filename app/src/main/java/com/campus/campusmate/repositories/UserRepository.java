package com.campus.campusmate.repositories;

import android.content.Context;

import androidx.annotation.Nullable;
import androidx.lifecycle.MutableLiveData;

import com.campus.campusmate.R;
import com.campus.campusmate.api.SupabaseApi;
import com.campus.campusmate.api.SupabaseAuthApi;
import com.campus.campusmate.api.dto.AuthRequest;
import com.campus.campusmate.api.dto.AuthResponse;
import com.campus.campusmate.api.dto.CreateAccountResponse;
import com.campus.campusmate.api.dto.CreateDisplayAccountRequest;
import com.campus.campusmate.api.dto.CreateStaffAccountRequest;
import com.campus.campusmate.api.dto.DeleteUserRequest;
import com.campus.campusmate.api.dto.EmailRequest;
import com.campus.campusmate.api.dto.SupabaseUser;
import com.campus.campusmate.api.dto.UpdatePasswordRequest;
import com.campus.campusmate.api.dto.VerifyOtpRequest;
import com.campus.campusmate.models.AuditLog;
import com.campus.campusmate.models.User;
import com.campus.campusmate.models.UserActivity;
import com.campus.campusmate.utils.InputSanitizer;
import com.campus.campusmate.utils.SessionManager;
import com.campus.campusmate.utils.SupabaseManager;
import com.campus.campusmate.utils.SupabaseStorage;

import timber.log.Timber;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;

public class UserRepository extends BaseRepository {

    /** Database index allowing one account per student ID; its name appears in the error. */
    private static final String STUDENT_ID_UNIQUE_INDEX = "users_student_id_number_key";

    private static UserRepository instance;
    private Context appContext;

    private UserRepository() {}

    public static synchronized UserRepository getInstance() {
        if (instance == null) instance = new UserRepository();
        return instance;
    }

    @Override
    public void init(Context context) {
        super.init(context);
        appContext = context.getApplicationContext();
    }

    // --- Authentication ---

    /**
     * Creates the login, uploads the school ID, then creates the pending profile.
     *
     * @param idImage JPEG of the student's school ID, or null for faculty
     */
    public void registerUser(String email, String password, User userModel, @Nullable byte[] idImage,
                             OnCompleteListener listener) {
        String sanitizedEmail = InputSanitizer.sanitizeEmail(email);

        // Ensure no stale session interferes with the sign-up call.
        session.saveTokens(null, null);

        String idNumber = userModel.getStudentIdNumber();
        if (idNumber == null) {
            signUp(sanitizedEmail, password, userModel, idImage, listener);
            return;
        }
        // Checked before signing up, so a refused student isn't left with a login and no profile.
        Map<String, Object> params = new HashMap<>();
        params.put("p_number", idNumber);
        enqueue(dataApi.isStudentIdAvailable(params), new OnResult<Boolean>() {
            @Override
            public void onSuccess(Boolean available) {
                if (Boolean.TRUE.equals(available)) {
                    signUp(sanitizedEmail, password, userModel, idImage, listener);
                } else {
                    listener.onError(appContext.getString(R.string.student_id_taken));
                }
            }

            @Override
            public void onError(String message) {
                Timber.e("Student ID availability check failed: %s", message);
                listener.onError(appContext.getString(R.string.student_id_lookup_failed));
            }
        });
    }

    private void signUp(String sanitizedEmail, String password, User userModel, @Nullable byte[] idImage,
                        OnCompleteListener listener) {
        Timber.d("Registering new account via Supabase Auth");

        authApi.signUp(new AuthRequest(sanitizedEmail, password)).enqueue(new Callback<AuthResponse>() {
            @Override
            public void onResponse(Call<AuthResponse> call, Response<AuthResponse> response) {
                if (!response.isSuccessful() || response.body() == null || !response.body().isSuccess()) {
                    String errorBody = "No details";
                    try {
                        if (response.errorBody() != null) errorBody = response.errorBody().string();
                    } catch (Exception e) {
                        Timber.e(e, "Failed to read sign-up error body");
                    }

                    Timber.e("Auth sign-up FAILED " + response.code() + ": " + errorBody);

                    if (response.code() == 422 || errorBody.toLowerCase(java.util.Locale.ROOT).contains("already registered")) {
                        resumeRegistration(sanitizedEmail, password, userModel, idImage, listener);
                    } else {
                        listener.onError("Registration failed: " + errorBody);
                    }
                    return;
                }

                completeRegistration(response.body(), sanitizedEmail, userModel, idImage, listener);
            }

            @Override
            public void onFailure(Call<AuthResponse> call, Throwable t) {
                listener.onError(t.getMessage());
            }
        });
    }

    /**
     * The email already has a login. If it belongs to this person (same password) but has no
     * profile, an earlier attempt stopped partway, e.g. the connection dropped during the ID
     * upload: finish it, since otherwise that email could never register or sign in.
     */
    private void resumeRegistration(String email, String password, User userModel,
                                    @Nullable byte[] idImage, OnCompleteListener listener) {
        String alreadyRegistered = "Email address is already registered";
        enqueue(authApi.signIn("password", new AuthRequest(email, password)), new OnResult<AuthResponse>() {
            @Override
            public void onSuccess(AuthResponse auth) {
                if (auth == null || !auth.isSuccess()) {
                    listener.onError(alreadyRegistered);
                    return;
                }
                session.saveTokens(auth.accessToken, auth.refreshToken);
                Map<String, String> filter = new HashMap<>();
                filter.put("uid", "eq." + auth.getEffectiveUid());
                enqueue(dataApi.getUsers(filter), new OnResult<List<User>>() {
                    @Override
                    public void onSuccess(List<User> profiles) {
                        if (profiles != null && profiles.isEmpty()) {
                            completeRegistration(auth, email, userModel, idImage, listener);
                        } else {
                            session.saveTokens(null, null);
                            listener.onError(alreadyRegistered);
                        }
                    }

                    @Override
                    public void onError(String message) {
                        session.saveTokens(null, null);
                        listener.onError(message);
                    }
                });
            }

            @Override
            public void onError(String message) {
                listener.onError(alreadyRegistered);
            }
        });
    }

    /** Uploads the school ID (if any) as the newly created login, then creates its profile. */
    private void completeRegistration(AuthResponse auth, String email, User userModel,
                                      @Nullable byte[] idImage, OnCompleteListener listener) {
        String uid = auth.getEffectiveUid();
        // The upload and profile insert are authenticated as the new user (the storage and
        // users_insert_self RLS policies check auth.uid()), so the session must be saved first.
        session.saveTokens(auth.accessToken, auth.refreshToken);
        if (idImage == null) {
            insertProfile(uid, email, userModel, null, listener);
            return;
        }
        SupabaseStorage.uploadStudentId(appContext, idImage, uid, new SupabaseStorage.UploadCallback() {
            @Override
            public void onSuccess(String path) {
                insertProfile(uid, email, userModel, path, listener);
            }

            @Override
            public void onFailure(String errorMessage) {
                Timber.e("School ID upload FAILED: %s", errorMessage);
                session.saveTokens(null, null);
                listener.onError("Couldn't upload your ID. Check your connection and try again.");
            }
        });
    }

    private void insertProfile(String uid, String email, User userModel, @Nullable String idImagePath,
                               OnCompleteListener listener) {
        Map<String, Object> userData = new HashMap<>();
        userData.put("uid", uid);
        userData.put("email", email);
        userData.put("role", userModel.getRole());
        userData.put("first_name", userModel.getFirstName());
        userData.put("middle_name", userModel.getMiddleName());
        userData.put("last_name", userModel.getLastName());
        userData.put("department", userModel.getDepartment());
        userData.put("status", User.STATUS_PENDING);
        userData.put("email_verified", false);
        userData.put("created_at", System.currentTimeMillis());
        userData.put("block", userModel.getBlock());
        userData.put("year_level", userModel.getYearLevel());
        userData.put("address", userModel.getAddress());
        userData.put("profession", userModel.getProfession());
        userData.put("organization_name", userModel.getOrganizationName());
        userData.put("organization_description", userModel.getOrganizationDescription());
        userData.put("organization_id", userModel.getOrganizationId());
        userData.put("id_image_path", idImagePath);
        userData.put("student_id_number", userModel.getStudentIdNumber());

        dataApi.insertUserMap(userData, "return=minimal").enqueue(new Callback<Void>() {
            @Override
            public void onResponse(Call<Void> call, Response<Void> response) {
                if (response.isSuccessful()) {
                    logAudit(uid, email, AuditLog.ACTION_CREATE,
                            AuditLog.TARGET_USER, uid, "User registered");
                    listener.onSuccess();
                } else {
                    String errorBody = "No details";
                    try {
                        if (response.errorBody() != null) errorBody = response.errorBody().string();
                    } catch (Exception e) {
                        Timber.e(e, "Failed to read profile-insert error body");
                    }
                    Timber.e("Profile insert FAILED " + response.code() + ": " + errorBody);
                    session.saveTokens(null, null);
                    // Someone else registered the same ID since the check in registerUser.
                    listener.onError(errorBody.contains(STUDENT_ID_UNIQUE_INDEX)
                            ? appContext.getString(R.string.student_id_taken)
                            : "Registration failed: " + errorBody);
                }
            }

            @Override
            public void onFailure(Call<Void> call, Throwable t) {
                session.saveTokens(null, null);
                listener.onError(t.getMessage());
            }
        });
    }

    public void loginUser(String email, String password, OnLoginListener listener) {
        String sanitizedEmail = InputSanitizer.sanitizeEmail(email);

        // Ensure no stale tokens interfere with the sign-in call itself.
        session.saveTokens(null, null);

        Timber.d("Attempting login");

        authApi.signIn("password", new AuthRequest(sanitizedEmail, password)).enqueue(new Callback<AuthResponse>() {
            @Override
            public void onResponse(Call<AuthResponse> call, Response<AuthResponse> response) {
                if (!response.isSuccessful() || response.body() == null || !response.body().isSuccess()) {
                    Timber.w("Sign-in failed: " + response.code());
                    listener.onError("invalid_credentials");
                    return;
                }

                AuthResponse auth = response.body();
                String uid = auth.getEffectiveUid();
                session.saveTokens(auth.accessToken, auth.refreshToken);

                Map<String, String> filter = new HashMap<>();
                filter.put("uid", "eq." + uid);
                dataApi.getUsers(filter).enqueue(new Callback<List<User>>() {
                    @Override
                    public void onResponse(Call<List<User>> call, Response<List<User>> response) {
                        if (response.isSuccessful() && response.body() != null && !response.body().isEmpty()) {
                            User user = response.body().get(0);
                            Timber.d("Login profile loaded");
                            finishLogin(user, listener);
                        } else {
                            Timber.e("No profile row for authenticated user");
                            session.saveTokens(null, null);
                            listener.onError("server_error");
                        }
                    }

                    @Override
                    public void onFailure(Call<List<User>> call, Throwable t) {
                        Timber.e("Profile fetch network failure: " + t.getMessage());
                        session.saveTokens(null, null);
                        listener.onError("network_error");
                    }
                });
            }

            @Override
            public void onFailure(Call<AuthResponse> call, Throwable t) {
                Timber.e("Login network failure: " + t.getMessage());
                listener.onError("network_error");
            }
        });
    }

    private void finishLogin(User user, OnLoginListener listener) {
        if (User.STATUS_REJECTED.equals(user.getStatus())) {
            listener.onError("account_rejected");
        } else if (User.ROLE_ADMIN.equals(user.getRole())) {
            // Admins are always allowed if not explicitly rejected
            listener.onSuccess(user);
        } else if (!User.STATUS_APPROVED.equals(user.getStatus())
                && !User.ROLE_LIVE_DISPLAY.equals(user.getRole())) {
            listener.onError("account_pending");
        } else {
            logActivity(UserActivity.ACTION_LOGIN, null);
            listener.onSuccess(user);
        }
    }

    /**
     * Adds a login/logout entry to the admin activity log (the server skips admin and Live
     * Display accounts). Best effort: a missed entry must never block signing in or out.
     *
     * @param accessToken token to send it with, or null for the current session's
     */
    private void logActivity(String action, String accessToken) {
        Map<String, Object> params = new HashMap<>();
        params.put("p_action", action);
        Call<Void> call = accessToken != null
                ? dataApi.logActivityAs("Bearer " + accessToken, params)
                : dataApi.logActivity(params);
        call.enqueue(new Callback<Void>() {
            @Override
            public void onResponse(Call<Void> c, Response<Void> response) {
                if (!response.isSuccessful()) Timber.w("Activity log (%s) failed: %d", action, response.code());
            }

            @Override
            public void onFailure(Call<Void> c, Throwable t) {
                Timber.w("Activity log (%s) failed: %s", action, t.getMessage());
            }
        });
    }

    // --- Forgot Password (Email OTP) ---

    public void sendPasswordResetOtp(String email, OnCompleteListener listener) {
        String sanitizedEmail = InputSanitizer.sanitizeEmail(email);

        // No client-side "does this email exist" pre-check: public.users' RLS policy
        // (users_select_self_or_admin) is scoped `to authenticated` only, so an anonymous
        // pre-login request — which is exactly what this call is — always gets zero rows back
        // regardless of whether the account exists, making that check permanently false-negative
        // ("No account found") for every real user. Supabase's own /recover endpoint already
        // no-ops safely (200, no email) for unregistered addresses, which is also the standard,
        // enumeration-safe way to handle this: never reveal via the response whether an email
        // is registered.
        enqueue(authApi.recover(new EmailRequest(sanitizedEmail)), new OnResult<Void>() {
            @Override
            public void onSuccess(Void body) {
                listener.onSuccess();
            }

            @Override
            public void onError(String message) {
                listener.onError(message != null ? message : "Failed to send verification code");
            }
        });
    }

    public void verifyPasswordResetOtp(String email, String otp, OnCompleteListener listener) {
        String sanitizedEmail = InputSanitizer.sanitizeEmail(email);
        VerifyOtpRequest req = new VerifyOtpRequest(sanitizedEmail, otp.trim());
        enqueue(authApi.verifyOtp(req), new OnResult<AuthResponse>() {
            @Override
            public void onSuccess(AuthResponse auth) {
                if (auth == null || !auth.isSuccess()) {
                    listener.onError("Invalid or expired code");
                    return;
                }
                // Temporary recovery session; used only to authorize the password update below,
                // then cleared in resetPassword() so it never becomes a real logged-in session.
                session.saveTokens(auth.accessToken, auth.refreshToken);
                listener.onSuccess();
            }

            @Override
            public void onError(String message) {
                listener.onError("Invalid or expired code");
            }
        });
    }

    public void resetPassword(String email, String newPassword, OnCompleteListener listener) {
        enqueue(authApi.updateUser(new UpdatePasswordRequest(newPassword)), new OnResult<SupabaseUser>() {
            @Override
            public void onSuccess(SupabaseUser body) {
                // Only end the recovery session once the password actually changed — it's
                // no longer needed, and shouldn't be left around to accidentally act as a
                // logged-in session.
                session.clearSession();
                listener.onSuccess();
            }

            @Override
            public void onError(String message) {
                // Deliberately NOT clearing the session here: a rejection at this step is
                // usually recoverable (e.g. Supabase's password policy, or "new password must
                // differ from the old one"), and the user should be able to just try a
                // different password from step 3. Clearing the recovery token on every failure
                // meant the very next attempt always failed too — now with no valid session at
                // all — showing the same generic error for a completely different reason and
                // making the reset effectively impossible without restarting from step 1.
                Timber.w("Password reset failed: %s", message);
                listener.onError(message != null ? message : "Failed to reset password");
            }
        });
    }

    public void logout() {
        String userId = session.getUserId();
        String userEmail = session.getUserEmail();
        String accessToken = session.getAccessToken();
        if (userId != null) {
            logAudit(userId, userEmail, AuditLog.ACTION_LOGOUT,
                    AuditLog.TARGET_USER, userId, "User logged out");
        }
        // Sent with the outgoing session's own token, since it's cleared right below.
        if (accessToken != null) logActivity(UserActivity.ACTION_LOGOUT, accessToken);
        session.clearSession();
    }

    // --- Profile ---

    public void fetchUserProfile(String uid, OnUserFetchedListener listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("uid", "eq." + uid);

        Timber.d("Fetching user profile");

        dataApi.getUsers(filter).enqueue(new Callback<List<User>>() {
            @Override
            public void onResponse(Call<List<User>> call, Response<List<User>> response) {
                if (response.isSuccessful() && response.body() != null) {
                    if (!response.body().isEmpty()) {
                        User user = response.body().get(0);
                        Timber.d("Profile found");
                        listener.onFetched(user);
                    } else {
                        Timber.w("Profile not found for requested user");
                        listener.onError("user_not_found");
                    }
                } else {
                    String error = "Unknown";
                    try {
                        if (response.errorBody() != null) error = response.errorBody().string();
                    } catch (Exception e) {
                        Timber.e(e, "Failed to read profile-fetch error body");
                    }
                    Timber.e("Fetch failed: " + error);
                    listener.onError(error);
                }
            }

            @Override
            public void onFailure(Call<List<User>> call, Throwable t) {
                Timber.e("Network Failure: " + t.getMessage());
                listener.onError(t.getMessage());
            }
        });
    }

    public void observeUserProfile(String uid, MutableLiveData<User> liveData) {
        fetchUserProfile(uid, new OnUserFetchedListener() {
            @Override public void onFetched(User user) { liveData.postValue(user); }
            @Override public void onError(String message) { liveData.postValue(null); }
        });
    }

    /**
     * Sets (or clears, when {@code url} is {@code null}) only the user's profile photo. Unlike
     * {@link #updateUserProfile}, no other column is sent, so a stale cached profile can't
     * overwrite newer changes (or trip the role/status privilege trigger).
     */
    public void updateProfileImageUrl(String uid, @Nullable String url, OnCompleteListener listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("uid", "eq." + uid);
        Map<String, Object> fields = new HashMap<>();
        // Empty string rather than null: the shared Gson instance drops null map values, which
        // would turn a "remove photo" PATCH into a no-op.
        fields.put("profile_image_url", url != null ? url : "");
        fields.put("updated_at", System.currentTimeMillis());
        enqueue(dataApi.patchUserMap(filter, fields, "return=minimal"), new OnResult<Void>() {
            @Override
            public void onSuccess(Void body) {
                listener.onSuccess();
            }

            @Override
            public void onError(String message) {
                listener.onError(message);
            }
        });
    }

    public void updateUserProfile(String uid, User user, OnCompleteListener listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("uid", "eq." + uid);
        Map<String, Object> fields = buildUserPatch(user);

        Timber.d("Updating user profile");

        dataApi.patchUserMap(filter, fields, "return=minimal").enqueue(new Callback<Void>() {
            @Override
            public void onResponse(Call<Void> call, Response<Void> response) {
                if (response.isSuccessful()) {
                    listener.onSuccess();
                } else {
                    String errorBody = "Update failed";
                    try {
                        if (response.errorBody() != null) {
                            errorBody = response.errorBody().string();
                            Timber.e("Update Error " + response.code() + ": " + errorBody);
                        }
                    } catch (Exception e) {
                        Timber.e(e, "Failed to read profile-update error body");
                    }
                    listener.onError(errorBody);
                }
            }

            @Override
            public void onFailure(Call<Void> call, Throwable t) {
                listener.onError(t.getMessage());
            }
        });
    }

    public void updateUserStatus(String uid, String status, OnCompleteListener listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("uid", "eq." + uid);
        Map<String, Object> fields = new HashMap<>();
        fields.put("status", status);
        updateUserFields(filter, fields, new OnCompleteListener() {
            @Override
            public void onSuccess() {
                // Record the decision so it shows in the admin Approval History.
                String action = User.STATUS_APPROVED.equals(status) ? AuditLog.ACTION_APPROVE
                        : User.STATUS_REJECTED.equals(status) ? AuditLog.ACTION_REJECT : null;
                if (action != null) {
                    logAudit(session.getUserId(), session.getUserName(), action, AuditLog.TARGET_USER, uid,
                            AuditLog.ACTION_APPROVE.equals(action) ? "Account approved" : "Account rejected");
                }
                listener.onSuccess();
            }

            @Override
            public void onError(String message) {
                listener.onError(message);
            }
        });
    }

    public void updateUserFields(Map<String, String> filter, Map<String, Object> fields, OnCompleteListener listener) {
        enqueue(dataApi.patchUser(filter, fields, "return=minimal"), new OnResult<Void>() {
            @Override
            public void onSuccess(Void body) {
                listener.onSuccess();
            }

            @Override
            public void onError(String message) {
                // Re-approving a rejected student whose ID another account has used since.
                listener.onError(message != null && message.contains(STUDENT_ID_UNIQUE_INDEX)
                        ? appContext.getString(R.string.student_id_taken_admin) : "Update failed");
            }
        });
    }

    // --- Admin: Display accounts ---

    /**
     * Creates a dedicated "live_display" login for a signage kiosk device via the
     * create-display-account Edge Function, which runs with the service-role key so this
     * doesn't authenticate the caller as the new account (unlike {@link #registerUser}).
     */
    public void createDisplayAccount(String email, String password, String label, OnCompleteListener listener) {
        String sanitizedEmail = InputSanitizer.sanitizeEmail(email);
        dataApi.createDisplayAccount(new CreateDisplayAccountRequest(sanitizedEmail, password, label))
                .enqueue(new Callback<CreateAccountResponse>() {
                    @Override
                    public void onResponse(Call<CreateAccountResponse> call, Response<CreateAccountResponse> response) {
                        CreateAccountResponse body = response.body();
                        if (response.isSuccessful() && body != null && body.success) {
                            listener.onSuccess();
                            return;
                        }

                        String message = "Failed to create display account";
                        try {
                            if (response.errorBody() != null) {
                                String raw = response.errorBody().string();
                                String parsed = new org.json.JSONObject(raw).optString("error", null);
                                if (parsed != null && !parsed.isEmpty()) message = parsed;
                            }
                        } catch (Exception e) {
                            Timber.e(e, "Failed to read create-display-account error body");
                        }
                        Timber.e("Create display account failed (" + response.code() + "): " + message);
                        listener.onError(message);
                    }

                    @Override
                    public void onFailure(Call<CreateAccountResponse> call, Throwable t) {
                        listener.onError(t.getMessage());
                    }
                });
    }

    // --- Admin: Staff accounts ---

    /**
     * Creates an approved staff/officer login via the create-staff-account Edge Function
     * (service role, so the admin stays signed in). {@code request.access} decides what the
     * account can do; see {@link CreateStaffAccountRequest}.
     */
    public void createStaffAccount(CreateStaffAccountRequest request, OnCompleteListener listener) {
        dataApi.createStaffAccount(request).enqueue(new Callback<CreateAccountResponse>() {
            @Override
            public void onResponse(Call<CreateAccountResponse> call, Response<CreateAccountResponse> response) {
                CreateAccountResponse body = response.body();
                if (response.isSuccessful() && body != null && body.success) {
                    listener.onSuccess();
                    return;
                }
                String message = "Failed to create staff account";
                try {
                    if (response.errorBody() != null) {
                        String raw = response.errorBody().string();
                        String parsed = new org.json.JSONObject(raw).optString("error", null);
                        if (parsed != null && !parsed.isEmpty()) message = parsed;
                    }
                } catch (Exception e) {
                    Timber.e(e, "Failed to read create-staff-account error body");
                }
                Timber.e("Create staff account failed (%d): %s", response.code(), message);
                listener.onError(message);
            }

            @Override
            public void onFailure(Call<CreateAccountResponse> call, Throwable t) {
                listener.onError(t.getMessage());
            }
        });
    }

    // --- Admin: Delete user ---

    /**
     * Permanently deletes a user's account via the delete-user Edge Function, which removes
     * their Supabase Auth login with the service-role key. The database then cascades the
     * profile row and the announcements, events and notifications they own. The function
     * refuses to delete the caller or any admin account, and writes the audit log itself.
     */
    public void deleteUser(String uid, OnCompleteListener listener) {
        dataApi.deleteUser(new DeleteUserRequest(uid))
                .enqueue(new Callback<CreateAccountResponse>() {
                    @Override
                    public void onResponse(Call<CreateAccountResponse> call, Response<CreateAccountResponse> response) {
                        CreateAccountResponse body = response.body();
                        if (response.isSuccessful() && body != null && body.success) {
                            listener.onSuccess();
                            return;
                        }

                        String message = "Failed to delete user";
                        try {
                            if (response.errorBody() != null) {
                                String raw = response.errorBody().string();
                                String parsed = new org.json.JSONObject(raw).optString("error", null);
                                if (parsed != null && !parsed.isEmpty()) message = parsed;
                            }
                        } catch (Exception e) {
                            Timber.e(e, "Failed to read delete-user error body");
                        }
                        if (response.code() == 404) {
                            message = "Delete service isn't deployed (supabase/functions/delete-user)";
                        }
                        Timber.e("Delete user failed (" + response.code() + "): " + message);
                        listener.onError(message);
                    }

                    @Override
                    public void onFailure(Call<CreateAccountResponse> call, Throwable t) {
                        listener.onError(t.getMessage());
                    }
                });
    }

    // --- Admin: Fetch all users ---

    /**
     * Loads every user row, walked in {@link com.campus.campusmate.utils.Constants#BULK_FETCH_CHUNK_SIZE}
     * chunks instead of one unbounded request — this feeds both the admin dashboard stat counts
     * and the Users browse list, both of which need the complete set.
     */
    public void fetchAllUsers(MutableLiveData<List<User>> liveData) {
        Map<String, String> filter = new HashMap<>();
        filter.put("order", "created_at.asc");
        fetchAllPages(
                (range, callback) -> enqueue(dataApi.getUsersPaged(filter, range), callback),
                new OnResult<List<User>>() {
                    @Override
                    public void onSuccess(List<User> body) {
                        liveData.postValue(body);
                    }

                    @Override
                    public void onError(String message) {
                        liveData.postValue(null);
                    }
                });
    }

    public void fetchPendingUsers(MutableLiveData<List<User>> liveData) {
        Map<String, String> filter = new HashMap<>();
        filter.put("status", "eq." + User.STATUS_PENDING);
        filter.put("order", "created_at.asc");
        fetchAllPages(
                (range, callback) -> enqueue(dataApi.getUsersPaged(filter, range), callback),
                new OnResult<List<User>>() {
                    @Override
                    public void onSuccess(List<User> body) {
                        liveData.postValue(body);
                    }

                    @Override
                    public void onError(String message) {
                        liveData.postValue(null);
                    }
                });
    }

    // --- Audit ---


    private Map<String, Object> buildUserPatch(User user) {
        Map<String, Object> m = new HashMap<>();
        m.put("first_name", user.getFirstName());
        m.put("last_name", user.getLastName());
        m.put("middle_name", user.getMiddleName());
        m.put("department", user.getDepartment());
        m.put("profile_image_url", user.getProfileImageUrl());
        m.put("role", user.getRole());
        m.put("status", user.getStatus());
        m.put("block", user.getBlock());
        m.put("year_level", user.getYearLevel());
        m.put("address", user.getAddress());
        m.put("profession", user.getProfession());
        m.put("organization_name", user.getOrganizationName());
        m.put("organization_description", user.getOrganizationDescription());
        m.put("organization_id", user.getOrganizationId());
        m.put("created_at", user.getCreatedAt());
        m.put("updated_at", System.currentTimeMillis());
        return m;
    }

    // --- Listeners ---

    public interface OnCompleteListener {
        void onSuccess();
        void onError(String message);
    }

    public interface OnLoginListener {
        void onSuccess(User user);
        void onError(String message);
    }

    public interface OnUserFetchedListener {
        void onFetched(User user);
        void onError(String message);
    }
}
