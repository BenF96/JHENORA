package com.campus.campusmate.models;

import com.google.gson.annotations.SerializedName;

/**
 * One person's view of an announcement or event (a {@code post_views} row), with the viewer's
 * profile embedded for the admin Viewers screen. Each person appears at most once per post.
 */
public class PostView {

    public static final String TYPE_ANNOUNCEMENT = "announcement";
    public static final String TYPE_EVENT = "event";

    private String postType;
    private String postId;
    private String userId;
    /** When the person first opened the post, epoch millis. */
    private long viewedAt;
    /** The viewer's profile, embedded by PostgREST ({@code users(...)}). */
    @SerializedName("users")
    private User user;

    public String getPostType() { return postType; }
    public String getPostId() { return postId; }
    public String getUserId() { return userId; }
    public long getViewedAt() { return viewedAt; }
    public User getUser() { return user; }
}
