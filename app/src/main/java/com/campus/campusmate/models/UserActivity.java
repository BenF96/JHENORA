package com.campus.campusmate.models;

import com.google.gson.annotations.SerializedName;

/**
 * One entry of the admin activity log ({@code user_activity}): a login, logout or post view,
 * with the person's profile embedded. Written only by server functions; see
 * supabase/migrations/20261218000004_add_user_activity.sql.
 */
public class UserActivity {

    public static final String ACTION_LOGIN = "login";
    public static final String ACTION_LOGOUT = "logout";
    public static final String ACTION_VIEW_ANNOUNCEMENT = "view_announcement";
    public static final String ACTION_VIEW_EVENT = "view_event";

    private long id;
    private String userId;
    private String action;
    /** The post viewed, for view actions. */
    private String targetId;
    /** The post's title when it was viewed. */
    private String targetTitle;
    private long createdAt;
    @SerializedName("users")
    private User user;

    public long getId() { return id; }
    public String getUserId() { return userId; }
    public String getAction() { return action; }
    public String getTargetId() { return targetId; }
    public String getTargetTitle() { return targetTitle; }
    public long getCreatedAt() { return createdAt; }
    public User getUser() { return user; }

    public boolean isView() {
        return ACTION_VIEW_ANNOUNCEMENT.equals(action) || ACTION_VIEW_EVENT.equals(action);
    }
}
