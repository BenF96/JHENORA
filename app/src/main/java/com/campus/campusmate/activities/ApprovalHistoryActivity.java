package com.campus.campusmate.activities;

import android.content.Intent;
import android.graphics.Typeface;
import android.view.LayoutInflater;
import android.view.View;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.lifecycle.ViewModelProvider;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.adapters.ApprovalHistoryAdapter;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityApprovalHistoryBinding;
import com.campus.campusmate.models.ApprovalRecord;
import com.campus.campusmate.models.AuditLog;
import com.campus.campusmate.repositories.ApprovalHistoryRepository;
import com.campus.campusmate.services.LiveUpdates;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.UiUtils;
import com.campus.campusmate.viewmodels.ApprovalHistoryViewModel;

/**
 * Admin > Approvals > History: the record of every approved and rejected announcement,
 * event and user account — who decided, when, and why (for rejections) — newest first,
 * filterable by decision and type, with infinite scroll. Tapping a post opens it.
 */
public class ApprovalHistoryActivity extends BaseActivity<ActivityApprovalHistoryBinding> {

    private ApprovalHistoryViewModel viewModel;
    private ApprovalHistoryAdapter adapter;

    @Override
    protected ActivityApprovalHistoryBinding inflateBinding(LayoutInflater inflater) {
        return ActivityApprovalHistoryBinding.inflate(inflater);
    }

    @Override
    protected void setupViews() {
        viewModel = new ViewModelProvider(this).get(ApprovalHistoryViewModel.class);

        binding.btnBack.setOnClickListener(v -> finish());

        adapter = new ApprovalHistoryAdapter(this);
        adapter.setListener(this::openPost);
        binding.rvHistory.setAdapter(adapter);
        binding.rvHistory.addOnScrollListener(new RecyclerView.OnScrollListener() {
            @Override
            public void onScrolled(@NonNull RecyclerView rv, int dx, int dy) {
                if (dy <= 0) return;
                LinearLayoutManager lm = (LinearLayoutManager) rv.getLayoutManager();
                if (lm != null && lm.findLastVisibleItemPosition() >= adapter.getItemCount() - 5) {
                    viewModel.loadMore();
                }
            }
        });
        binding.swipeRefresh.setOnRefreshListener(() -> viewModel.reload());

        setupFilters();
        updateChips();

        if (viewModel.records.getValue() == null) viewModel.reload();
        // Live: a decision changes the post's/account's status, so reload when those change.
        LiveUpdates.observe(this, this::reloadIfAtTop,
                LiveUpdates.TABLE_ANNOUNCEMENTS, LiveUpdates.TABLE_EVENTS, LiveUpdates.TABLE_USERS);
    }

    @Override
    protected void setupObservers() {
        viewModel.records.observe(this, list -> {
            adapter.submitList(list);
            binding.tvEmpty.setVisibility(list != null && list.isEmpty() ? View.VISIBLE : View.GONE);
        });
        viewModel.isLoading.observe(this, loading -> {
            if (!Boolean.TRUE.equals(loading)) binding.swipeRefresh.setRefreshing(false);
            else if (adapter.getItemCount() == 0) binding.swipeRefresh.setRefreshing(true);
        });
        viewModel.error.observe(this, message -> {
            if (message != null) UiUtils.showToast(this, getString(R.string.error_generic));
        });
    }

    /**
     * New decisions appear at the top; reload only while the admin is at the top so a live
     * update never yanks the list out from under someone reading further down.
     */
    private void reloadIfAtTop() {
        LinearLayoutManager lm = (LinearLayoutManager) binding.rvHistory.getLayoutManager();
        if (lm == null || lm.findFirstVisibleItemPosition() <= 1) viewModel.reload();
    }

    private void setupFilters() {
        binding.chipDecisionAll.setOnClickListener(v -> setAction(null));
        binding.chipDecisionApproved.setOnClickListener(v -> setAction(AuditLog.ACTION_APPROVE));
        binding.chipDecisionRejected.setOnClickListener(v -> setAction(AuditLog.ACTION_REJECT));
        binding.chipTypeAll.setOnClickListener(v -> setType(null));
        binding.chipTypeAnnouncements.setOnClickListener(v -> setType(AuditLog.TARGET_ANNOUNCEMENT));
        binding.chipTypeEvents.setOnClickListener(v -> setType(AuditLog.TARGET_EVENT));
        binding.chipTypeUsers.setOnClickListener(v -> setType(AuditLog.TARGET_USER));
    }

    private void setAction(@Nullable String action) {
        ApprovalHistoryRepository.Query q = viewModel.getQuery();
        viewModel.setQuery(new ApprovalHistoryRepository.Query(action, q.targetType));
        updateChips();
    }

    private void setType(@Nullable String type) {
        ApprovalHistoryRepository.Query q = viewModel.getQuery();
        viewModel.setQuery(new ApprovalHistoryRepository.Query(q.action, type));
        updateChips();
    }

    private void updateChips() {
        ApprovalHistoryRepository.Query q = viewModel.getQuery();
        style(binding.chipDecisionAll, q.action == null);
        style(binding.chipDecisionApproved, AuditLog.ACTION_APPROVE.equals(q.action));
        style(binding.chipDecisionRejected, AuditLog.ACTION_REJECT.equals(q.action));
        style(binding.chipTypeAll, q.targetType == null);
        style(binding.chipTypeAnnouncements, AuditLog.TARGET_ANNOUNCEMENT.equals(q.targetType));
        style(binding.chipTypeEvents, AuditLog.TARGET_EVENT.equals(q.targetType));
        style(binding.chipTypeUsers, AuditLog.TARGET_USER.equals(q.targetType));
    }

    private void style(TextView chip, boolean selected) {
        chip.setSelected(selected);
        chip.setBackgroundResource(selected ? R.drawable.bg_chip_selected : R.drawable.bg_chip_unselected);
        chip.setTextColor(getColor(selected ? R.color.white : R.color.text_secondary));
        chip.setTypeface(null, selected ? Typeface.BOLD : Typeface.NORMAL);
    }

    private void openPost(ApprovalRecord record) {
        AuditLog log = record.getLog();
        boolean event = AuditLog.TARGET_EVENT.equals(log.getTargetType());
        Intent intent = new Intent(this, event ? EventDetailActivity.class : AnnouncementDetailActivity.class);
        intent.putExtra(event ? Constants.EXTRA_EVENT_ID : Constants.EXTRA_ANNOUNCEMENT_ID, log.getTargetId());
        startActivity(intent);
    }
}
