package com.campus.campusmate.viewmodels;

import androidx.lifecycle.MutableLiveData;
import androidx.lifecycle.ViewModel;

import com.campus.campusmate.models.ApprovalRecord;
import com.campus.campusmate.repositories.ApprovalHistoryRepository;
import com.campus.campusmate.repositories.BaseRepository;
import com.campus.campusmate.utils.Constants;

import java.util.ArrayList;
import java.util.List;

/**
 * Backs the admin Approval History screen: approve/reject decisions, loaded a page at a time
 * (infinite scroll) for the current {@link ApprovalHistoryRepository.Query}.
 */
public class ApprovalHistoryViewModel extends ViewModel {

    /** Everything loaded so far for the current query, newest first. */
    public final MutableLiveData<List<ApprovalRecord>> records = new MutableLiveData<>();
    public final MutableLiveData<Boolean> isLoading = new MutableLiveData<>(false);
    public final MutableLiveData<String> error = new MutableLiveData<>();

    private final ApprovalHistoryRepository repo = ApprovalHistoryRepository.getInstance();
    private ApprovalHistoryRepository.Query query = ApprovalHistoryRepository.Query.defaults();
    private final List<ApprovalRecord> loaded = new ArrayList<>();
    private boolean endReached = false;
    private boolean loadingPage = false;
    /** Bumped per reload so a page from an older query can't land in the new list. */
    private int generation = 0;

    public ApprovalHistoryRepository.Query getQuery() {
        return query;
    }

    /** Switches to {@code newQuery} and loads its first page. */
    public void setQuery(ApprovalHistoryRepository.Query newQuery) {
        query = newQuery;
        reload();
    }

    /** Reloads the first page of the current query (pull to refresh, filter change, live update). */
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
        repo.fetchPage(query, loaded.size(), Constants.PAGE_SIZE, new BaseRepository.OnPageListener<ApprovalRecord>() {
            @Override
            public void onLoaded(List<ApprovalRecord> page) {
                if (gen != generation) return;
                loaded.addAll(page);
                endReached = page.size() < Constants.PAGE_SIZE;
                loadingPage = false;
                isLoading.postValue(false);
                records.postValue(new ArrayList<>(loaded));
            }

            @Override
            public void onError(String message) {
                if (gen != generation) return;
                loadingPage = false;
                isLoading.postValue(false);
                error.postValue(message);
                if (loaded.isEmpty()) records.postValue(new ArrayList<>());
            }
        });
    }
}
