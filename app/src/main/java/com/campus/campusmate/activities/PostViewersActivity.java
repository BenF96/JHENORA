package com.campus.campusmate.activities;

import com.campus.campusmate.services.LiveUpdates;
import android.content.Context;
import android.content.Intent;
import android.graphics.Typeface;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.lifecycle.ViewModelProvider;

import com.campus.campusmate.R;
import com.campus.campusmate.adapters.PostViewerAdapter;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityPostViewersBinding;
import com.campus.campusmate.models.PostView;
import com.campus.campusmate.models.User;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.PostFilters;
import com.campus.campusmate.utils.UiUtils;
import com.campus.campusmate.viewmodels.PostViewersViewModel;

import java.util.ArrayList;
import java.util.List;

/**
 * Admin-only monitor of who viewed an announcement or event: the share of its student
 * audience that has opened it, the students who did (with department, year and block), the
 * students who haven't yet, and any faculty/organization viewers. Opened from the view count
 * on a post's detail screen.
 */
public class PostViewersActivity extends BaseActivity<ActivityPostViewersBinding> {

    private enum Tab { VIEWED, NOT_VIEWED, OTHERS }

    private PostViewersViewModel viewModel;
    private PostViewerAdapter adapter;
    private Tab tab = Tab.VIEWED;
    private String query = "";

    private String postType;
    private String postId;
    private String visibility;
    private String department;
    private String authorRole;

    /** Builds the intent that opens this screen for one post. */
    public static Intent intent(@NonNull Context context, @NonNull String postType, @NonNull String postId,
                                @Nullable String title, @Nullable String visibility,
                                @Nullable String department, @Nullable String authorRole) {
        return new Intent(context, PostViewersActivity.class)
                .putExtra(Constants.EXTRA_POST_TYPE, postType)
                .putExtra(Constants.EXTRA_POST_ID, postId)
                .putExtra(Constants.EXTRA_POST_TITLE, title)
                .putExtra(Constants.EXTRA_POST_VISIBILITY, visibility)
                .putExtra(Constants.EXTRA_POST_DEPARTMENT, department)
                .putExtra(Constants.EXTRA_POST_AUTHOR_ROLE, authorRole);
    }

    @Override
    protected ActivityPostViewersBinding inflateBinding(LayoutInflater inflater) {
        return ActivityPostViewersBinding.inflate(inflater);
    }

    @Override
    protected void setupViews() {
        Intent in = getIntent();
        postType = in.getStringExtra(Constants.EXTRA_POST_TYPE);
        postId = in.getStringExtra(Constants.EXTRA_POST_ID);
        // Viewer lists are admin data (RLS returns only the caller's own row to anyone else).
        if (postType == null || postId == null || !session.isAdmin()) {
            finish();
            return;
        }
        visibility = in.getStringExtra(Constants.EXTRA_POST_VISIBILITY);
        department = in.getStringExtra(Constants.EXTRA_POST_DEPARTMENT);
        authorRole = in.getStringExtra(Constants.EXTRA_POST_AUTHOR_ROLE);
        binding.tvPostTitle.setText(in.getStringExtra(Constants.EXTRA_POST_TITLE));

        viewModel = new ViewModelProvider(this).get(PostViewersViewModel.class);
        adapter = new PostViewerAdapter(this);
        binding.rvViewers.setAdapter(adapter);

        binding.btnBack.setOnClickListener(v -> finish());
        binding.btnRefresh.setOnClickListener(v -> load());
        binding.chipViewed.setOnClickListener(v -> selectTab(Tab.VIEWED));
        binding.chipNotViewed.setOnClickListener(v -> selectTab(Tab.NOT_VIEWED));
        binding.chipOthers.setOnClickListener(v -> selectTab(Tab.OTHERS));
        binding.etSearch.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {}

            @Override
            public void afterTextChanged(Editable s) {
                query = s.toString();
                render();
            }
        });

        updateTabChips(null);
        if (viewModel.report.getValue() == null) load();
        // Live: reload when this data changes anywhere (another device, an admin, etc).
        LiveUpdates.observe(this, () -> load(),
                LiveUpdates.TABLE_POST_VIEWS);
    }

    @Override
    protected void setupObservers() {
        if (viewModel == null) return;
        viewModel.isLoading.observe(this, loading -> {
            boolean show = Boolean.TRUE.equals(loading) && viewModel.report.getValue() == null;
            binding.progressBar.setVisibility(show ? View.VISIBLE : View.GONE);
        });
        viewModel.report.observe(this, report -> {
            bindSummary(report);
            updateTabChips(report);
            render();
        });
        viewModel.error.observe(this, message -> {
            if (message != null) UiUtils.showToast(this, getString(R.string.error_generic));
        });
    }

    private void load() {
        viewModel.load(postType, postId, visibility, department, authorRole);
    }

    private void selectTab(Tab newTab) {
        tab = newTab;
        updateTabChips(viewModel.report.getValue());
        render();
    }

    private void bindSummary(PostViewersViewModel.Report report) {
        boolean facultyPost = Constants.ROLE_FACULTY.equals(authorRole);
        if (facultyPost) {
            binding.tvReachPercent.setText("—");
            binding.tvReachDetail.setText("");
            binding.progressReach.setProgress(0);
            binding.tvAudience.setText(R.string.viewers_faculty_only);
            return;
        }
        int audience = report.studentAudience;
        int reached = report.studentsReached;
        int percent = audience > 0 ? Math.round(reached * 100f / audience) : 0;
        binding.tvReachPercent.setText(percent + "%");
        binding.tvReachDetail.setText(getString(R.string.viewers_reach_detail, reached, audience));
        binding.progressReach.setProgressCompat(percent, true);
        boolean general = Constants.VISIBILITY_GENERAL.equals(visibility);
        binding.tvAudience.setText(general || department == null
                ? getString(R.string.viewers_audience_general)
                : getString(R.string.viewers_audience_department, department));
    }

    private void updateTabChips(@Nullable PostViewersViewModel.Report report) {
        boolean facultyPost = Constants.ROLE_FACULTY.equals(authorRole);
        int viewed = report != null ? report.studentViewers.size() : 0;
        int notViewed = report != null ? report.studentsNotViewed.size() : 0;
        int others = report != null ? report.otherViewers.size() : 0;
        binding.chipViewed.setText(getString(R.string.viewers_tab_viewed, viewed));
        binding.chipNotViewed.setText(getString(R.string.viewers_tab_not_viewed, notViewed));
        binding.chipOthers.setText(getString(R.string.viewers_tab_others, others));

        // Students never see faculty posts: only the "Others" tab means anything there.
        binding.chipViewed.setVisibility(facultyPost ? View.GONE : View.VISIBLE);
        binding.chipNotViewed.setVisibility(facultyPost ? View.GONE : View.VISIBLE);
        if (facultyPost) tab = Tab.OTHERS;

        styleChip(binding.chipViewed, tab == Tab.VIEWED);
        styleChip(binding.chipNotViewed, tab == Tab.NOT_VIEWED);
        styleChip(binding.chipOthers, tab == Tab.OTHERS);
    }

    private void styleChip(TextView chip, boolean selected) {
        chip.setSelected(selected);
        chip.setBackgroundResource(selected ? R.drawable.bg_chip_selected : R.drawable.bg_chip_unselected);
        chip.setTextColor(getColor(selected ? R.color.white : R.color.text_secondary));
        chip.setTypeface(null, selected ? Typeface.BOLD : Typeface.NORMAL);
    }

    /** Shows the current tab's people, narrowed by the search box. */
    private void render() {
        PostViewersViewModel.Report report = viewModel.report.getValue();
        if (report == null) return;

        List<PostViewerAdapter.Row> rows = new ArrayList<>();
        int emptyMessage;
        switch (tab) {
            case NOT_VIEWED:
                for (User u : report.studentsNotViewed) {
                    if (matches(u)) rows.add(new PostViewerAdapter.Row(u, 0));
                }
                emptyMessage = R.string.viewers_empty_not_viewed;
                break;
            case OTHERS:
                addViews(rows, report.otherViewers);
                emptyMessage = R.string.viewers_empty_others;
                break;
            case VIEWED:
            default:
                addViews(rows, report.studentViewers);
                emptyMessage = R.string.viewers_empty_viewed;
                break;
        }
        adapter.submitList(rows);
        boolean empty = rows.isEmpty();
        binding.tvEmpty.setText(empty && !query.trim().isEmpty() ? R.string.viewers_empty_search : emptyMessage);
        binding.tvEmpty.setVisibility(empty ? View.VISIBLE : View.GONE);
    }

    private void addViews(List<PostViewerAdapter.Row> rows, List<PostView> views) {
        for (PostView v : views) {
            if (matches(v.getUser())) rows.add(new PostViewerAdapter.Row(v.getUser(), v.getViewedAt()));
        }
    }

    private boolean matches(@Nullable User u) {
        if (query.trim().isEmpty()) return true;
        if (u == null) return false;
        return PostFilters.matchesQuery(query, u.getFullName(), u.getEmail(), u.getDepartment(),
                u.getYearLevel(), u.getBlock(), u.getOrganizationName());
    }
}
