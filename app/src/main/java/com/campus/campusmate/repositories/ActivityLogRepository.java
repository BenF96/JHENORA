package com.campus.campusmate.repositories;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.campus.campusmate.models.UserActivity;
import com.campus.campusmate.utils.Constants;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Admin read access to the activity log ({@code user_activity}): logins, logouts and post
 * views, newest first, one page at a time and filtered on the server.
 */
public class ActivityLogRepository extends BaseRepository {

    /** Log columns plus the person's profile; {@code !inner} lets filters on users drop rows. */
    private static final String SELECT_WITH_USER =
            "id,user_id,action,target_id,target_title,created_at,"
                    + "users!inner(uid,first_name,middle_name,last_name,email,role,department,"
                    + "year_level,block,position)";

    /** What to show. Immutable; build a new one to change filters. */
    public static final class Query {
        /** Students only (default), or everyone who's logged. */
        public final boolean studentsOnly;
        /** null = every action; otherwise "logins" or "views". */
        @Nullable public final String actionGroup;
        /** null = every department. */
        @Nullable public final String department;
        /** Matched against first/last name and email; empty = no search. */
        @NonNull public final String search;

        public static final String GROUP_LOGINS = "logins";
        public static final String GROUP_VIEWS = "views";

        public Query(boolean studentsOnly, @Nullable String actionGroup,
                     @Nullable String department, @Nullable String search) {
            this.studentsOnly = studentsOnly;
            this.actionGroup = actionGroup;
            this.department = department;
            this.search = search != null ? search.trim() : "";
        }

        public static Query defaults() {
            return new Query(true, null, null, "");
        }
    }

    private static ActivityLogRepository instance;

    private ActivityLogRepository() {}

    public static synchronized ActivityLogRepository getInstance() {
        if (instance == null) instance = new ActivityLogRepository();
        return instance;
    }

    /** Loads entries {@code offset} .. {@code offset + limit - 1} matching {@code query}. */
    public void fetchPage(Query query, int offset, int limit, OnPageListener<UserActivity> listener) {
        Map<String, String> filter = new HashMap<>();
        if (query.studentsOnly) filter.put("users.role", "eq." + Constants.ROLE_STUDENT);
        if (query.department != null) filter.put("users.department", "eq." + query.department);
        if (Query.GROUP_LOGINS.equals(query.actionGroup)) {
            filter.put("action", "in.(" + UserActivity.ACTION_LOGIN + "," + UserActivity.ACTION_LOGOUT + ")");
        } else if (Query.GROUP_VIEWS.equals(query.actionGroup)) {
            filter.put("action", "in.(" + UserActivity.ACTION_VIEW_ANNOUNCEMENT + ","
                    + UserActivity.ACTION_VIEW_EVENT + ")");
        }
        String term = searchTerm(query.search);
        if (!term.isEmpty()) {
            filter.put("users.or", "(first_name.ilike.*" + term + "*,last_name.ilike.*" + term
                    + "*,email.ilike.*" + term + "*)");
        }
        // id breaks created_at ties so page offsets stay stable.
        filter.put("order", "created_at.desc,id.desc");
        String range = offset + "-" + (offset + limit - 1);
        enqueue(dataApi.getUserActivity(SELECT_WITH_USER, filter, range), new OnResult<List<UserActivity>>() {
            @Override
            public void onSuccess(List<UserActivity> body) {
                listener.onLoaded(body != null ? body : new ArrayList<>());
            }

            @Override
            public void onError(String message) {
                listener.onError(message);
            }
        });
    }

    /** Strips characters that are syntax in a PostgREST or/ilike filter. */
    private static String searchTerm(String raw) {
        return raw.replaceAll("[,()*:%\\\\\"]", " ").trim().replaceAll("\\s+", " ");
    }
}
