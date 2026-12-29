package com.campus.campusmate.models;

import androidx.annotation.Nullable;

/** A deleted (archived) announcement or event, as listed on the admin Archives page. */
public final class ArchivedPost {

    private final boolean event;
    private final String id;
    private final String title;
    private final String authorName;
    private final String archivedBy;
    private final long archivedAt;
    private final String restoreStatus;

    private ArchivedPost(boolean event, String id, String title, String authorName,
                         String archivedBy, long archivedAt, String fromStatus) {
        this.event = event;
        this.id = id;
        this.title = title;
        this.authorName = authorName;
        this.archivedBy = archivedBy;
        this.archivedAt = archivedAt;
        // Unknown previous status: send it back through approval rather than publish it.
        this.restoreStatus = fromStatus != null ? fromStatus : Announcement.STATUS_PENDING;
    }

    public static ArchivedPost from(Announcement a) {
        return new ArchivedPost(false, a.getId(), a.getTitle(), a.getAuthorName(),
                a.getArchivedBy(), a.getArchivedAt(), a.getArchivedFromStatus());
    }

    public static ArchivedPost from(Event e) {
        return new ArchivedPost(true, e.getId(), e.getTitle(), e.getAuthorName(),
                e.getArchivedBy(), e.getArchivedAt(), e.getArchivedFromStatus());
    }

    public boolean isEvent() { return event; }
    public String getId() { return id; }
    public String getTitle() { return title; }
    @Nullable public String getAuthorName() { return authorName; }
    /** Who deleted it; null if that wasn't recorded. */
    @Nullable public String getArchivedBy() { return archivedBy; }
    /** When it was deleted (epoch ms); 0 if that wasn't recorded. */
    public long getArchivedAt() { return archivedAt; }
    /** The status restoring returns it to: the one it had when it was deleted. */
    public String getRestoreStatus() { return restoreStatus; }
}
