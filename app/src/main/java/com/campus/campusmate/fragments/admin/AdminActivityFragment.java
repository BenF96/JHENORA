package com.campus.campusmate.fragments.admin;

import com.campus.campusmate.services.LiveUpdates;
import android.content.Intent;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;
import androidx.lifecycle.ViewModelProvider;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.activities.AnnouncementDetailActivity;
import com.campus.campusmate.activities.EventDetailActivity;
import com.campus.campusmate.adapters.ActivityLogAdapter;
import com.campus.campusmate.databinding.FragmentAdminActivityBinding;
import com.campus.campusmate.models.UserActivity;
import com.campus.campusmate.repositories.ActivityLogRepository;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.UiUtils;
import com.campus.campusmate.viewmodels.ActivityLogViewModel;

/**
 * Admin Dashboard > Activity: a timeline of what students (or everyone) do in the app —
 * logins, logouts and every announcement/event they open — newest first, with filters,
 * search and infinite scroll. Tapping a view entry opens that post.
 */
public class AdminActivityFragment extends Fragment {

    private static final long SEARCH_DEBOUNCE_MS = 400;

    private FragmentAdminActivityBinding binding;
    private ActivityLogViewModel viewModel;
    private ActivityLogAdapter adapter;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private Runnable pendingSearch;

    @Nullable
    @Override
    public View onCreateView(@NonNull LayoutInflater inflater, @Nullable ViewGroup container,
                             @Nullable Bundle savedInstanceState) {
        binding = FragmentAdminActivityBinding.inflate(inflater, container, false);
        return binding.getRoot();
    }

    @Override
    public void onViewCreated(@NonNull View view, @Nullable Bundle savedInstanceState) {
        super.onViewCreated(view, savedInstanceState);
        viewModel = new ViewModelProvider(this).get(ActivityLogViewModel.class);

        adapter = new ActivityLogAdapter(requireContext());
        adapter.setListener(this::openPost);
        binding.rvActivity.setAdapter(adapter);
        binding.rvActivity.addOnScrollListener(new RecyclerView.OnScrollListener() {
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
        setupSearch();
        observe();

        if (viewModel.entries.getValue() == null) viewModel.reload();
        updateChips();
        // Live: reload when this data changes anywhere (another device, an admin, etc).
        LiveUpdates.observe(getViewLifecycleOwner(), () -> reloadIfAtTop(),
                LiveUpdates.TABLE_USER_ACTIVITY);
    }

    @Override
    public void onResume() {
        super.onResume();
        // This ViewPager2 page stays alive while hidden; show fresh activity when it's reopened.
        if (viewModel != null && viewModel.entries.getValue() != null) viewModel.reload();
    }

    /**
     * New entries appear at the top; reload only while the admin is looking at the top so a
     * live update never yanks the list out from under someone reading further down.
     */
    private void reloadIfAtTop() {
        if (binding == null) return;
        LinearLayoutManager lm = (LinearLayoutManager) binding.rvActivity.getLayoutManager();
        if (lm == null || lm.findFirstVisibleItemPosition() <= 1) viewModel.reload();
    }

    private void setupFilters() {
        binding.chipStudents.setOnClickListener(v -> apply(q -> new ActivityLogRepository.Query(
                true, q.actionGroup, q.department, q.search)));
        binding.chipEveryone.setOnClickListener(v -> apply(q -> new ActivityLogRepository.Query(
                false, q.actionGroup, q.department, q.search)));
        binding.chipActionAll.setOnClickListener(v -> apply(q -> new ActivityLogRepository.Query(
                q.studentsOnly, null, q.department, q.search)));
        binding.chipActionLogins.setOnClickListener(v -> apply(q -> new ActivityLogRepository.Query(
                q.studentsOnly, ActivityLogRepository.Query.GROUP_LOGINS, q.department, q.search)));
        binding.chipActionViews.setOnClickListener(v -> apply(q -> new ActivityLogRepository.Query(
                q.studentsOnly, ActivityLogRepository.Query.GROUP_VIEWS, q.department, q.search)));
        binding.chipDeptAll.setOnClickListener(v -> setDept(null));
        binding.chipDeptBsit.setOnClickListener(v -> setDept(Constants.DEPT_BSIT));
        binding.chipDeptBtled.setOnClickListener(v -> setDept(Constants.DEPT_BTLED));
        binding.chipDeptBsed.setOnClickListener(v -> setDept(Constants.DEPT_BSED));
    }

    private void setDept(@Nullable String dept) {
        apply(q -> new ActivityLogRepository.Query(q.studentsOnly, q.actionGroup, dept, q.search));
    }

    private interface QueryChange {
        ActivityLogRepository.Query change(ActivityLogRepository.Query current);
    }

    private void apply(QueryChange change) {
        viewModel.setQuery(change.change(viewModel.getQuery()));
        updateChips();
    }

    private void setupSearch() {
        binding.etSearch.setText(viewModel.getQuery().search);
        binding.etSearch.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {}

            @Override
            public void afterTextChanged(Editable s) {
                String text = s.toString();
                if (pendingSearch != null) handler.removeCallbacks(pendingSearch);
                pendingSearch = () -> {
                    if (text.trim().equals(viewModel.getQuery().search)) return;
                    apply(q -> new ActivityLogRepository.Query(q.studentsOnly, q.actionGroup, q.department, text));
                };
                handler.postDelayed(pendingSearch, SEARCH_DEBOUNCE_MS);
            }
        });
    }

    private void observe() {
        viewModel.entries.observe(getViewLifecycleOwner(), list -> {
            adapter.submitList(list);
            binding.tvEmpty.setVisibility(list != null && list.isEmpty() ? View.VISIBLE : View.GONE);
        });
        viewModel.isLoading.observe(getViewLifecycleOwner(), loading -> {
            if (!Boolean.TRUE.equals(loading)) binding.swipeRefresh.setRefreshing(false);
            else if (adapter.getItemCount() == 0) binding.swipeRefresh.setRefreshing(true);
        });
        viewModel.error.observe(getViewLifecycleOwner(), message -> {
            if (message != null) UiUtils.showToast(requireContext(), getString(R.string.error_generic));
        });
    }

    private void updateChips() {
        ActivityLogRepository.Query q = viewModel.getQuery();
        style(binding.chipStudents, q.studentsOnly);
        style(binding.chipEveryone, !q.studentsOnly);
        style(binding.chipActionAll, q.actionGroup == null);
        style(binding.chipActionLogins, ActivityLogRepository.Query.GROUP_LOGINS.equals(q.actionGroup));
        style(binding.chipActionViews, ActivityLogRepository.Query.GROUP_VIEWS.equals(q.actionGroup));
        style(binding.chipDeptAll, q.department == null);
        style(binding.chipDeptBsit, Constants.DEPT_BSIT.equals(q.department));
        style(binding.chipDeptBtled, Constants.DEPT_BTLED.equals(q.department));
        style(binding.chipDeptBsed, Constants.DEPT_BSED.equals(q.department));
    }

    private void style(TextView chip, boolean selected) {
        chip.setSelected(selected);
        chip.setBackgroundResource(selected ? R.drawable.bg_chip_selected : R.drawable.bg_chip_unselected);
        chip.setTextColor(requireContext().getColor(selected ? R.color.white : R.color.text_secondary));
        chip.setTypeface(null, selected ? Typeface.BOLD : Typeface.NORMAL);
    }

    private void openPost(UserActivity e) {
        boolean event = UserActivity.ACTION_VIEW_EVENT.equals(e.getAction());
        Intent intent = new Intent(requireContext(), event ? EventDetailActivity.class : AnnouncementDetailActivity.class);
        intent.putExtra(event ? Constants.EXTRA_EVENT_ID : Constants.EXTRA_ANNOUNCEMENT_ID, e.getTargetId());
        startActivity(intent);
    }

    @Override
    public void onDestroyView() {
        if (pendingSearch != null) handler.removeCallbacks(pendingSearch);
        binding = null;
        super.onDestroyView();
    }
}
