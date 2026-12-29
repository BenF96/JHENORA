package com.campus.campusmate.fragments.admin;

import android.content.Intent;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;

import androidx.annotation.NonNull;
import androidx.lifecycle.ViewModelProvider;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.activities.AnnouncementDetailActivity;
import com.campus.campusmate.activities.EventDetailActivity;
import com.campus.campusmate.adapters.ArchivedPostAdapter;
import com.campus.campusmate.base.BaseFragment;
import com.campus.campusmate.databinding.FragmentAdminArchivesBinding;
import com.campus.campusmate.models.ArchivedPost;
import com.campus.campusmate.services.LiveUpdates;
import com.campus.campusmate.utils.ArchiveDialogs;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.SessionManager;
import com.campus.campusmate.utils.UiUtils;
import com.campus.campusmate.viewmodels.ArchivesViewModel;

/**
 * Admin > Archives: announcements and events deleted by anyone, most recently deleted first.
 * Admins can open one, restore it to the status it had, or delete it permanently.
 */
public class AdminArchivesFragment extends BaseFragment<FragmentAdminArchivesBinding>
        implements ArchivedPostAdapter.OnArchivedPostListener {

    private ArchivesViewModel viewModel;
    private ArchivedPostAdapter adapter;
    private SessionManager session;

    @Override
    protected FragmentAdminArchivesBinding inflateBinding(LayoutInflater inflater, ViewGroup container) {
        return FragmentAdminArchivesBinding.inflate(inflater, container, false);
    }

    @Override
    protected void setupViews() {
        viewModel = new ViewModelProvider(this).get(ArchivesViewModel.class);
        session = new SessionManager(requireContext());

        adapter = new ArchivedPostAdapter(this);
        binding.rvArchives.setAdapter(adapter);
        binding.rvArchives.addOnScrollListener(new RecyclerView.OnScrollListener() {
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

        binding.chipAnnouncements.setOnClickListener(v -> showEvents(false));
        binding.chipEvents.setOnClickListener(v -> showEvents(true));
        updateChips();

        // Live: posts deleted or restored anywhere, including from the detail screens.
        LiveUpdates.observe(getViewLifecycleOwner(), this::reloadIfAtTop,
                LiveUpdates.TABLE_ANNOUNCEMENTS, LiveUpdates.TABLE_EVENTS);
    }

    @Override
    public void onResume() {
        super.onResume();
        // The pager keeps this page alive, so catch up on posts deleted from other tabs.
        reloadIfAtTop();
    }

    @Override
    protected void setupObservers() {
        viewModel.posts.observe(getViewLifecycleOwner(), list -> {
            adapter.submitList(list);
            binding.tvEmpty.setText(viewModel.isShowingEvents()
                    ? R.string.archives_empty_events : R.string.archives_empty_announcements);
            binding.tvEmpty.setVisibility(list != null && list.isEmpty() ? View.VISIBLE : View.GONE);
        });
        viewModel.isLoading.observe(getViewLifecycleOwner(), loading -> {
            if (!Boolean.TRUE.equals(loading)) binding.swipeRefresh.setRefreshing(false);
            else if (adapter.getItemCount() == 0) binding.swipeRefresh.setRefreshing(true);
        });
        viewModel.successMessage.observe(getViewLifecycleOwner(), event -> {
            String message = event != null ? event.getContentIfNotHandled() : null;
            if (message != null) UiUtils.showToast(requireContext(), message);
        });
        viewModel.errorMessage.observe(getViewLifecycleOwner(), event -> {
            String message = event != null ? event.getContentIfNotHandled() : null;
            if (message != null) UiUtils.showToast(requireContext(), message);
        });
    }

    /** Reloads only at the top, so the list never jumps while someone is reading further down. */
    private void reloadIfAtTop() {
        LinearLayoutManager lm = (LinearLayoutManager) binding.rvArchives.getLayoutManager();
        if (lm == null || lm.findFirstVisibleItemPosition() <= 1) viewModel.reload();
    }

    private void showEvents(boolean events) {
        viewModel.setShowingEvents(events);
        updateChips();
    }

    private void updateChips() {
        binding.chipAnnouncements.setSelected(!viewModel.isShowingEvents());
        binding.chipEvents.setSelected(viewModel.isShowingEvents());
    }

    @Override
    public void onOpen(ArchivedPost post) {
        Intent intent = new Intent(requireContext(),
                post.isEvent() ? EventDetailActivity.class : AnnouncementDetailActivity.class);
        intent.putExtra(post.isEvent() ? Constants.EXTRA_EVENT_ID : Constants.EXTRA_ANNOUNCEMENT_ID, post.getId());
        startActivity(intent);
    }

    @Override
    public void onRestore(ArchivedPost post) {
        ArchiveDialogs.confirmRestore(requireContext(), post, () ->
                viewModel.restore(post, session.getUserId(), session.getUserName()));
    }

    @Override
    public void onDeletePermanently(ArchivedPost post) {
        ArchiveDialogs.confirmDeletePermanently(requireContext(), post, () ->
                viewModel.deletePermanently(post, session.getUserId(), session.getUserName()));
    }
}
