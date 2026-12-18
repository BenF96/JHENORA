package com.campus.campusmate.repositories;

import com.campus.campusmate.models.PostView;
import com.campus.campusmate.models.User;
import com.campus.campusmate.utils.Constants;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Admin read access to who viewed a post ({@code post_views}) and to the students a post is
 * meant to reach, for the Viewers monitoring screen. Recording a view lives in
 * {@link AnnouncementRepository#recordView} / {@link EventRepository#recordView}.
 */
public class PostViewRepository extends BaseRepository {

    /** post_views columns plus the viewer's profile fields the Viewers screen shows. */
    private static final String SELECT_VIEWS_WITH_USER =
            "post_type,post_id,user_id,viewed_at,"
                    + "users(uid,first_name,middle_name,last_name,email,role,department,"
                    + "block,year_level,organization_name,profile_image_url)";

    private static PostViewRepository instance;

    private PostViewRepository() {}

    public static synchronized PostViewRepository getInstance() {
        if (instance == null) instance = new PostViewRepository();
        return instance;
    }

    /** Loads everyone who viewed post {@code postId} of {@code postType}, most recent first. */
    public void fetchViewers(String postType, String postId, OnListListener<PostView> listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("post_type", "eq." + postType);
        filter.put("post_id", "eq." + postId);
        filter.put("order", "viewed_at.desc,user_id.asc");
        fetchAllPages(
                (range, callback) -> enqueue(
                        dataApi.getPostViews(SELECT_VIEWS_WITH_USER, filter, range), callback),
                forward(listener));
    }

    /**
     * Loads the approved students a post can reach: every student for a General post, or the
     * students of {@code department} for a department-only one ({@code department} null =
     * General).
     */
    public void fetchStudentAudience(String department, OnListListener<User> listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("role", "eq." + Constants.ROLE_STUDENT);
        filter.put("status", "eq." + User.STATUS_APPROVED);
        if (department != null && !department.isEmpty()) {
            filter.put("department", "eq." + department);
        }
        filter.put("order", "last_name.asc,first_name.asc,uid.asc");
        fetchAllPages(
                (range, callback) -> enqueue(dataApi.getUsersPaged(filter, range), callback),
                forward(listener));
    }

    private static <T> OnResult<List<T>> forward(OnListListener<T> listener) {
        return new OnResult<List<T>>() {
            @Override
            public void onSuccess(List<T> body) {
                listener.onLoaded(body != null ? body : new java.util.ArrayList<>());
            }

            @Override
            public void onError(String message) {
                listener.onError(message);
            }
        };
    }

    public interface OnListListener<T> {
        void onLoaded(List<T> items);
        void onError(String message);
    }
}
