package com.campus.campusmate.repositories;

import androidx.annotation.Nullable;

import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.ApprovalRecord;
import com.campus.campusmate.models.AuditLog;
import com.campus.campusmate.models.Event;
import com.campus.campusmate.models.User;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Admin read access to the approval history: every approve/reject decision recorded in
 * {@code audit_logs} (announcements, events and user accounts), newest first, one page at a
 * time. Each page's post titles and account names are looked up in one request per type.
 */
public class ApprovalHistoryRepository extends BaseRepository {

    private static final String SELECT_LOG = "id,user_id,user_email,action,target_type,target_id,details,timestamp";
    /** Only UUIDs go into an {@code in.(...)} filter, so a stray id can't break the lookup. */
    private static final Pattern UUID_PATTERN = Pattern.compile(
            "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");

    /** What to show. Immutable; build a new one to change filters. */
    public static final class Query {
        /** null = approvals and rejections; otherwise {@link AuditLog#ACTION_APPROVE} or {@link AuditLog#ACTION_REJECT}. */
        @Nullable public final String action;
        /** null = every type; otherwise an {@code AuditLog.TARGET_*} of announcement, event or user. */
        @Nullable public final String targetType;

        public Query(@Nullable String action, @Nullable String targetType) {
            this.action = action;
            this.targetType = targetType;
        }

        public static Query defaults() {
            return new Query(null, null);
        }
    }

    private static ApprovalHistoryRepository instance;

    private ApprovalHistoryRepository() {}

    public static synchronized ApprovalHistoryRepository getInstance() {
        if (instance == null) instance = new ApprovalHistoryRepository();
        return instance;
    }

    /** Loads decisions {@code offset} .. {@code offset + limit - 1} matching {@code query}. */
    public void fetchPage(Query query, int offset, int limit, OnPageListener<ApprovalRecord> listener) {
        Map<String, String> filter = new HashMap<>();
        filter.put("action", query.action != null
                ? "eq." + query.action
                : "in.(" + AuditLog.ACTION_APPROVE + "," + AuditLog.ACTION_REJECT + ")");
        filter.put("target_type", query.targetType != null
                ? "eq." + query.targetType
                : "in.(" + AuditLog.TARGET_ANNOUNCEMENT + "," + AuditLog.TARGET_EVENT + ","
                        + AuditLog.TARGET_USER + ")");
        // id breaks timestamp ties so page offsets stay stable.
        filter.put("order", "timestamp.desc,id.desc");
        String range = offset + "-" + (offset + limit - 1);
        enqueue(dataApi.getAuditLogs(SELECT_LOG, filter, range), new OnResult<List<AuditLog>>() {
            @Override
            public void onSuccess(List<AuditLog> body) {
                resolveTargets(body != null ? body : new ArrayList<>(), listener);
            }

            @Override
            public void onError(String message) {
                listener.onError(message);
            }
        });
    }

    /**
     * Looks up the names of the posts and accounts in {@code logs}, then delivers the page.
     * A failed lookup only costs the names: the entries are still shown.
     */
    private void resolveTargets(List<AuditLog> logs, OnPageListener<ApprovalRecord> listener) {
        Set<String> announcementIds = idsOf(logs, AuditLog.TARGET_ANNOUNCEMENT);
        Set<String> eventIds = idsOf(logs, AuditLog.TARGET_EVENT);
        Set<String> userIds = idsOf(logs, AuditLog.TARGET_USER);

        Map<String, String[]> names = new HashMap<>();
        int lookups = (announcementIds.isEmpty() ? 0 : 1) + (eventIds.isEmpty() ? 0 : 1)
                + (userIds.isEmpty() ? 0 : 1);
        if (lookups == 0) {
            listener.onLoaded(build(logs, names));
            return;
        }
        // Retrofit delivers callbacks on the main thread, so a plain counter is safe.
        int[] remaining = {lookups};
        Runnable done = () -> {
            if (--remaining[0] == 0) listener.onLoaded(build(logs, names));
        };

        if (!announcementIds.isEmpty()) {
            Map<String, String> f = new HashMap<>();
            f.put("id", inList(announcementIds));
            enqueue(dataApi.getAnnouncements("id,title,author_name", f, rangeFor(announcementIds)),
                    new OnResult<List<Announcement>>() {
                        @Override
                        public void onSuccess(List<Announcement> body) {
                            if (body != null) {
                                for (Announcement a : body) {
                                    names.put(key(AuditLog.TARGET_ANNOUNCEMENT, a.getId()),
                                            new String[]{a.getTitle(), a.getAuthorName()});
                                }
                            }
                            done.run();
                        }

                        @Override
                        public void onError(String message) {
                            done.run();
                        }
                    });
        }
        if (!eventIds.isEmpty()) {
            Map<String, String> f = new HashMap<>();
            f.put("id", inList(eventIds));
            enqueue(dataApi.getEvents("id,title,author_name", f, rangeFor(eventIds)),
                    new OnResult<List<Event>>() {
                        @Override
                        public void onSuccess(List<Event> body) {
                            if (body != null) {
                                for (Event e : body) {
                                    names.put(key(AuditLog.TARGET_EVENT, e.getId()),
                                            new String[]{e.getTitle(), e.getAuthorName()});
                                }
                            }
                            done.run();
                        }

                        @Override
                        public void onError(String message) {
                            done.run();
                        }
                    });
        }
        if (!userIds.isEmpty()) {
            Map<String, String> f = new HashMap<>();
            f.put("select", "uid,first_name,middle_name,last_name,email,role,department,position");
            f.put("uid", inList(userIds));
            enqueue(dataApi.getUsers(f), new OnResult<List<User>>() {
                @Override
                public void onSuccess(List<User> body) {
                    if (body != null) {
                        for (User u : body) {
                            String name = u.getFullName();
                            if (name == null || name.isEmpty()) name = u.getEmail();
                            names.put(key(AuditLog.TARGET_USER, u.getUid()),
                                    new String[]{name, userDetails(u)});
                        }
                    }
                    done.run();
                }

                @Override
                public void onError(String message) {
                    done.run();
                }
            });
        }
    }

    private static List<ApprovalRecord> build(List<AuditLog> logs, Map<String, String[]> names) {
        List<ApprovalRecord> records = new ArrayList<>(logs.size());
        for (AuditLog log : logs) {
            String[] found = names.get(key(log.getTargetType(), log.getTargetId()));
            records.add(new ApprovalRecord(log,
                    found != null ? found[0] : null,
                    found != null ? found[1] : null));
        }
        return records;
    }

    private static Set<String> idsOf(List<AuditLog> logs, String targetType) {
        Set<String> ids = new LinkedHashSet<>();
        for (AuditLog log : logs) {
            String id = log.getTargetId();
            if (targetType.equals(log.getTargetType()) && id != null && UUID_PATTERN.matcher(id).matches()) {
                ids.add(id);
            }
        }
        return ids;
    }

    private static String inList(Set<String> ids) {
        return "in.(" + String.join(",", ids) + ")";
    }

    private static String rangeFor(Set<String> ids) {
        return "0-" + (ids.size() - 1);
    }

    private static String key(@Nullable String type, @Nullable String id) {
        return type + ":" + id;
    }

    /** "Faculty · BSIT" style line for an account. */
    @Nullable
    private static String userDetails(User u) {
        List<String> parts = new ArrayList<>();
        if (u.getDisplayRole() != null && !u.getDisplayRole().trim().isEmpty()) parts.add(u.getDisplayRole().trim());
        if (u.getDepartment() != null && !u.getDepartment().trim().isEmpty()) parts.add(u.getDepartment().trim());
        return parts.isEmpty() ? null : String.join(" · ", parts);
    }
}
