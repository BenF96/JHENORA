package com.campus.campusmate.activities;

import com.campus.campusmate.services.LiveUpdates;
import android.content.Intent;
import android.view.LayoutInflater;
import android.view.View;

import androidx.lifecycle.ViewModelProvider;

import com.bumptech.glide.Glide;
import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityAnnouncementDetailBinding;
import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.ArchivedPost;
import com.campus.campusmate.models.PostView;
import com.campus.campusmate.utils.ArchiveDialogs;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.DateUtils;
import com.campus.campusmate.utils.DepartmentLogos;
import com.campus.campusmate.utils.UiUtils;
import com.campus.campusmate.viewmodels.AnnouncementViewModel;
import com.google.android.material.dialog.MaterialAlertDialogBuilder;

public class AnnouncementDetailActivity extends BaseActivity<ActivityAnnouncementDetailBinding> {

    private AnnouncementViewModel viewModel;
    private String announcementId;

    @Override
    protected ActivityAnnouncementDetailBinding inflateBinding(LayoutInflater inflater) {
        return ActivityAnnouncementDetailBinding.inflate(inflater);
    }

    @Override
    protected void setupViews() {
        announcementId = getIntent().getStringExtra(Constants.EXTRA_ANNOUNCEMENT_ID);
        if (announcementId == null) {
            finish();
            return;
        }

        viewModel = new ViewModelProvider(this).get(AnnouncementViewModel.class);

        binding.btnBack.setOnClickListener(v -> finish());
        viewModel.loadAnnouncement(announcementId);
        viewModel.recordView(announcementId);
        // Live: reload when this data changes anywhere (another device, an admin, etc).
        LiveUpdates.observe(this, () -> viewModel.loadAnnouncement(announcementId),
                LiveUpdates.TABLE_ANNOUNCEMENTS, LiveUpdates.TABLE_POST_VIEWS);
    }

    @Override
    protected void setupObservers() {
        viewModel.isLoading.observe(this, loading ->
                binding.progressBar.setVisibility(loading ? View.VISIBLE : View.GONE));

        viewModel.viewCount.observe(this, count -> {
            if (count != null) showViewCount(count);
        });

        viewModel.loadedAnnouncement.observe(this, a -> {
            if (a != null) {
                bindData(a);
            } else {
                UiUtils.showToast(this, getString(R.string.error_generic));
            }
        });

        viewModel.successMessage.observe(this, msgEvent -> {
            String msg = msgEvent != null ? msgEvent.getContentIfNotHandled() : null;
            if (msg != null) {
                UiUtils.showToast(this, msg);
                finish();
            }
        });

        viewModel.errorMessage.observe(this, msgEvent -> {
            String msg = msgEvent != null ? msgEvent.getContentIfNotHandled() : null;
            if (msg != null) UiUtils.showToast(this, msg);
        });
    }

    private void bindData(Announcement a) {
        binding.tvTitle.setText(a.getTitle());
        binding.tvAuthor.setText(a.getAuthorName() != null ? a.getAuthorName() : "");
        binding.tvDate.setText(DateUtils.formatDateTime(a.getCreatedAt()));
        // Admins can drill into who viewed it (and which students haven't).
        boolean admin = session.isAdmin();
        binding.tvSeeViewers.setVisibility(admin ? View.VISIBLE : View.GONE);
        binding.tvViews.setOnClickListener(admin ? v -> openViewers(a) : null);
        binding.tvSeeViewers.setOnClickListener(v -> openViewers(a));
        // The count from recordView() is fresher (it includes this view) once it's in.
        Long recorded = viewModel.viewCount.getValue();
        showViewCount(recorded != null ? Math.max(recorded, a.getViewCount()) : a.getViewCount());

        boolean isGeneral = Announcement.VISIBILITY_GENERAL.equals(a.getVisibility());
        String dept = isGeneral ? getString(R.string.label_general) : a.getDepartment();
        binding.tvDept.setText(dept != null ? dept : "");
        DepartmentLogos.bind(binding.tvDept, isGeneral ? Constants.DEPT_GENERAL : a.getDepartment());

        UiUtils.applyPriorityBadge(binding.tvPriority,
                a.getPriority() != null ? a.getPriority() : "normal");
        UiUtils.applyStatusBadge(binding.tvStatus,
                a.getStatus() != null ? a.getStatus() : "pending");

        setFieldRow(binding.tvWhatValue, a.getWhat());
        setFieldRow(binding.tvWhenValue, a.getWhen());
        setFieldRow(binding.tvWhereValue, a.getWhere());
        setFieldRow(binding.tvAdditionalValue, a.getAdditionalInfo());

        if (a.getImageUrl() != null && !a.getImageUrl().isEmpty()) {
            binding.ivCover.setVisibility(View.VISIBLE);
            Glide.with(this).load(a.getImageUrl()).into(binding.ivCover);
            binding.ivCover.setOnClickListener(v -> FullScreenImageActivity.start(this, a.getImageUrl()));
        } else {
            binding.ivCover.setVisibility(View.GONE);
        }

        if (a.getApprovedBy() != null) {
            binding.tvApprovedBy.setText("Approved by " + a.getApprovedBy());
            binding.tvApprovedBy.setVisibility(View.VISIBLE);
        } else {
            binding.tvApprovedBy.setVisibility(View.GONE);
        }

        boolean archived = a.isArchived();
        binding.tvArchived.setVisibility(archived ? View.VISIBLE : View.GONE);
        if (archived) {
            bindArchivedActions(a);
            return;
        }
        binding.btnEdit.setText(R.string.btn_edit);
        binding.btnDelete.setText(R.string.btn_delete);

        boolean canManage = session.isAdmin()
                || (session.getUserId() != null && session.getUserId().equals(a.getAuthorId()));
        binding.layoutOwnerActions.setVisibility(canManage ? View.VISIBLE : View.GONE);
        if (canManage) {
            binding.btnEdit.setOnClickListener(v -> {
                Intent intent = new Intent(this, CreateAnnouncementActivity.class);
                intent.putExtra(Constants.EXTRA_ANNOUNCEMENT_ID, a.getId());
                intent.putExtra(Constants.EXTRA_EDIT_MODE, true);
                startActivity(intent);
                finish();
            });
            binding.btnDelete.setOnClickListener(v -> confirmDelete(a));
        }
    }

    /** An archived post can't be edited: admins get Restore and Delete permanently instead. */
    private void bindArchivedActions(Announcement a) {
        binding.layoutOwnerActions.setVisibility(session.isAdmin() ? View.VISIBLE : View.GONE);
        binding.btnEdit.setText(R.string.archives_restore);
        binding.btnDelete.setText(R.string.archives_delete_forever);
        ArchivedPost post = ArchivedPost.from(a);
        binding.btnEdit.setOnClickListener(v -> ArchiveDialogs.confirmRestore(this, post, () ->
                viewModel.restoreAnnouncement(post.getId(), post.getRestoreStatus(),
                        session.getUserId(), session.getUserName())));
        binding.btnDelete.setOnClickListener(v -> ArchiveDialogs.confirmDeletePermanently(this, post, () ->
                viewModel.deleteAnnouncementPermanently(post.getId(),
                        session.getUserId(), session.getUserName())));
    }

    private void confirmDelete(Announcement a) {
        new MaterialAlertDialogBuilder(this)
                .setTitle(R.string.dialog_confirm_delete)
                .setMessage(R.string.dialog_confirm_delete_msg)
                .setPositiveButton(R.string.btn_delete, (d, w) ->
                        viewModel.deleteAnnouncement(a.getId(), session.getUserId(), session.getUserName()))
                .setNegativeButton(R.string.btn_cancel, null)
                .show();
    }

    private void setFieldRow(android.widget.TextView tv, String value) {
        if (tv == null) return;
        if (value != null && !value.isEmpty()) {
            tv.setText(value);
            tv.setVisibility(View.VISIBLE);
        } else {
            tv.setVisibility(View.GONE);
            View label = (View) tv.getParent();
            if (label != null) label.setVisibility(View.GONE);
        }
    }

    private void showViewCount(long count) {
        int n = (int) Math.min(count, Integer.MAX_VALUE);
        binding.tvViews.setText(getResources().getQuantityString(R.plurals.post_views, n, n));
    }

    private void openViewers(Announcement a) {
        startActivity(PostViewersActivity.intent(this, PostView.TYPE_ANNOUNCEMENT, a.getId(),
                a.getTitle(), a.getVisibility(), a.getDepartment(), a.getAuthorRole()));
    }
}
