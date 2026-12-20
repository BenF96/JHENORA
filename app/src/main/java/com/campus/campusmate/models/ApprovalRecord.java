package com.campus.campusmate.models;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

/**
 * One row of the admin Approval History: an approve/reject {@link AuditLog} entry plus the
 * name of what was decided on (post title or account name), looked up when the page loads.
 */
public class ApprovalRecord {

    @NonNull private final AuditLog log;
    /** Post title or account name; null when the post/account has since been deleted. */
    @Nullable private final String targetName;
    /** Author of the post, or role · department of the account; may be null. */
    @Nullable private final String targetDetails;

    public ApprovalRecord(@NonNull AuditLog log, @Nullable String targetName,
                          @Nullable String targetDetails) {
        this.log = log;
        this.targetName = targetName;
        this.targetDetails = targetDetails;
    }

    @NonNull public AuditLog getLog() { return log; }
    @Nullable public String getTargetName() { return targetName; }
    @Nullable public String getTargetDetails() { return targetDetails; }

    /** True if the target still exists (its name was found). */
    public boolean targetExists() { return targetName != null; }

    public boolean isApproval() { return AuditLog.ACTION_APPROVE.equals(log.getAction()); }

    /**
     * The rejection reason, taken from the log's details ("Announcement rejected: reason"),
     * or null when there isn't one.
     */
    @Nullable
    public String getRejectionReason() {
        if (isApproval()) return null;
        String details = log.getDetails();
        if (details == null) return null;
        int colon = details.indexOf(':');
        if (colon < 0) return null;
        String reason = details.substring(colon + 1).trim();
        return reason.isEmpty() ? null : reason;
    }
}
