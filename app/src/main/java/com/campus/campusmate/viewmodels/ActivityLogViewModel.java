package com.campus.campusmate.viewmodels;

import androidx.lifecycle.MutableLiveData;
import androidx.lifecycle.ViewModel;

import com.campus.campusmate.models.UserActivity;
import com.campus.campusmate.repositories.ActivityLogRepository;
import com.campus.campusmate.repositories.BaseRepository;
import com.campus.campusmate.utils.Constants;

import java.util.ArrayList;
import java.util.List;

/**
 * Backs Admin Dashboard > Activity: the activity log, loaded a page at a time (infinite
 * scroll) for the current {@link ActivityLogRepository.Query}.
 */
public class ActivityLogViewModel extends ViewModel {

    /** Everything loaded so far for the current query, newest first. */
    public final MutableLiveData<List<UserActivity>> entries = new MutableLiveData<>();
    public final MutableLiveData<Boolean> isLoading = new MutableLiveData<>(false);
    public final MutableLiveData<String> error = new MutableLiveData<>();

    private final ActivityLogRepository repo = ActivityLogRepository.getInstance();
    private ActivityLogRepository.Query query = ActivityLogRepository.Query.defaults();
    private final List<UserActivity> loaded = new ArrayList<>();
    private boolean endReached = false;
    private boolean loadingPage = false;
    /** Bumped per reload so a page from an older query can't land in the new list. */
    private int generation = 0;

    public ActivityLogRepository.Query getQuery() {
        return query;
    }

    /** Switches to {@code newQuery} and loads its first page. */
    public void setQuery(ActivityLogRepository.Query newQuery) {
        query = newQuery;
        reload();
    }

    /** Reloads the first page of the current query (pull to refresh, filter change). */
    public void reload() {
        generation++;
        loaded.clear();
        endReached = false;
        loadingPage = false;
        loadPage();
    }

    /** Loads the next page, if there is one and none is in flight. */
    public void loadMore() {
        if (!endReached && !loadingPage) loadPage();
    }

    private void loadPage() {
        int gen = generation;
        loadingPage = true;
        isLoading.setValue(true);
        repo.fetchPage(query, loaded.size(), Constants.PAGE_SIZE, new BaseRepository.OnPageListener<UserActivity>() {
            @Override
            public void onLoaded(List<UserActivity> page) {
                if (gen != generation) return;
                loaded.addAll(page);
                endReached = page.size() < Constants.PAGE_SIZE;
                loadingPage = false;
                isLoading.postValue(false);
                entries.postValue(new ArrayList<>(loaded));
            }

            @Override
            public void onError(String message) {
                if (gen != generation) return;
                loadingPage = false;
                isLoading.postValue(false);
                error.postValue(message);
                if (loaded.isEmpty()) entries.postValue(new ArrayList<>());
            }
        });
    }
}
