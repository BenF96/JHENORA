package com.campus.campusmate.utils;

import android.content.Context;

import com.campus.campusmate.R;
import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.ArchivedPost;
import com.google.android.material.dialog.MaterialAlertDialogBuilder;

/** Confirmations for acting on archived posts, shared by the Archives page and detail screens. */
public final class ArchiveDialogs {

    private ArchiveDialogs() {}

    /**
     * Confirms taking a live post down. Admins are asked to archive it; authors, who can't open
     * the archives or restore from them, are asked to delete it. Both move it to the archives.
     */
    public static void confirmArchive(Context context, boolean isAdmin, Runnable onConfirm) {
        new MaterialAlertDialogBuilder(context)
                .setTitle(isAdmin ? R.string.archives_archive_title : R.string.dialog_confirm_delete)
                .setMessage(isAdmin ? R.string.archives_archive_message : R.string.dialog_confirm_delete_msg)
                .setPositiveButton(isAdmin ? R.string.archives_archive : R.string.btn_delete,
                        (d, w) -> onConfirm.run())
                .setNegativeButton(R.string.btn_cancel, null)
                .show();
    }

    public static void confirmRestore(Context context, ArchivedPost post, Runnable onConfirm) {
        new MaterialAlertDialogBuilder(context)
                .setTitle(R.string.archives_restore_title)
                .setMessage(context.getString(R.string.archives_restore_message, post.getTitle(),
                        context.getString(statusLabel(post.getRestoreStatus()))))
                .setPositiveButton(R.string.archives_restore, (d, w) -> onConfirm.run())
                .setNegativeButton(R.string.btn_cancel, null)
                .show();
    }

    public static void confirmDeletePermanently(Context context, ArchivedPost post, Runnable onConfirm) {
        new MaterialAlertDialogBuilder(context)
                .setTitle(R.string.archives_delete_title)
                .setMessage(context.getString(R.string.archives_delete_message, post.getTitle()))
                .setPositiveButton(R.string.archives_delete_forever, (d, w) -> onConfirm.run())
                .setNegativeButton(R.string.btn_cancel, null)
                .show();
    }

    /** String resource naming an approval status. */
    public static int statusLabel(String status) {
        if (Announcement.STATUS_APPROVED.equals(status)) return R.string.status_approved;
        if (Announcement.STATUS_REJECTED.equals(status)) return R.string.status_rejected;
        return R.string.status_pending;
    }
}
