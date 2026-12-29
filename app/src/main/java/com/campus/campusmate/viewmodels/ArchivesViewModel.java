package com.campus.campusmate.viewmodels;

import android.app.Application;

import androidx.annotation.NonNull;
import androidx.lifecycle.MutableLiveData;

import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseViewModel;
import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.ArchivedPost;
import com.campus.campusmate.repositories.AnnouncementRepository;
import com.campus.campusmate.repositories.BaseRepository.OnPageListener;
import com.campus.campusmate.repositories.EventRepository;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.Event;

import java.util.ArrayList;
import java.util.List;

/**
 * Backs the admin Archives page: deleted announcements or events, loaded a page at a time
 * (infinite scroll), with restore and permanent delete.
 */
public class ArchivesViewModel extends BaseViewModel {

    /** Everything loaded so far for the current tab, most recently deleted first. */
    public final MutableLiveData<List<ArchivedPost>> posts = new MutableLiveData<>();
    public final MutableLiveData<Event<String>> successMessage = new MutableLiveData<>();

    private final AnnouncementRepository announcementRepo = AnnouncementRepository.getInstance();
    private final EventRepository eventRepo = EventRepository.getInstance();
    private final List<ArchivedPost> loaded = new ArrayList<>();
    private boolean showingEvents = false;
    private boolean endReached = false;
    private boolean loadingPage = false;
    /** Bumped per reload so a page requested before it can't land in the new list. */
    private int generation = 0;

    public ArchivesViewModel(@NonNull Application application) {
        super(application);
    }

    public boolean isShowingEvents() {
        return showingEvents;
    }

    /** Switches between archived events and archived announcements. */
    public void setShowingEvents(boolean events) {
        if (events == showingEvents) return;
        showingEvents = events;
        // Don't leave the other tab's posts on screen while this one loads.
        posts.setValue(null);
        reload();
    }

    /** Reloads the first page (pull to refresh, tab change, live update). */
    public void reload() {
        generation++;
        loaded.clear();
        endReached = false;
        loadPage();
    }

    /** Loads the next page, if there is one and none is in flight. */
    public void loadMore() {
        if (!endReached && !loadingPage) loadPage();
    }

    private void loadPage() {
        int gen = generation;
        loadingPage = true;
        setLoading(true);
        if (showingEvents) {
            eventRepo.fetchArchivedEventsPage(loaded.size(), Constants.PAGE_SIZE,
                    new OnPageListener<com.campus.campusmate.models.Event>() {
                        @Override
                        public void onLoaded(List<com.campus.campusmate.models.Event> page) {
                            List<ArchivedPost> items = new ArrayList<>();
                            for (com.campus.campusmate.models.Event e : page) items.add(ArchivedPost.from(e));
                            onPage(gen, items);
                        }

                        @Override
                        public void onError(String message) {
                            onPageFailed(gen);
                        }
                    });
        } else {
            announcementRepo.fetchArchivedAnnouncementsPage(loaded.size(), Constants.PAGE_SIZE,
                    new OnPageListener<Announcement>() {
                        @Override
                        public void onLoaded(List<Announcement> page) {
                            List<ArchivedPost> items = new ArrayList<>();
                            for (Announcement a : page) items.add(ArchivedPost.from(a));
                            onPage(gen, items);
                        }

                        @Override
                        public void onError(String message) {
                            onPageFailed(gen);
                        }
                    });
        }
    }

    private void onPage(int gen, List<ArchivedPost> page) {
        if (gen != generation) return;
        loaded.addAll(page);
        endReached = page.size() < Constants.PAGE_SIZE;
        loadingPage = false;
        setLoading(false);
        posts.setValue(new ArrayList<>(loaded));
    }

    private void onPageFailed(int gen) {
        if (gen != generation) return;
        loadingPage = false;
        setError(getApplication().getString(R.string.archives_load_failed));
    }

    /** Returns {@code post} to the status it had before it was deleted. */
    public void restore(ArchivedPost post, String adminId, String adminName) {
        String message = post.isEvent() ? "Event restored" : "Announcement restored";
        if (post.isEvent()) {
            eventRepo.restoreEvent(post.getId(), post.getRestoreStatus(), adminId, adminName,
                    eventDone(message));
        } else {
            announcementRepo.restoreAnnouncement(post.getId(), post.getRestoreStatus(), adminId, adminName,
                    announcementDone(message));
        }
    }

    /** Removes {@code post} for good. */
    public void deletePermanently(ArchivedPost post, String adminId, String adminName) {
        String message = post.isEvent() ? "Event permanently deleted" : "Announcement permanently deleted";
        if (post.isEvent()) {
            eventRepo.deleteEventPermanently(post.getId(), adminId, adminName, eventDone(message));
        } else {
            announcementRepo.deleteAnnouncementPermanently(post.getId(), adminId, adminName,
                    announcementDone(message));
        }
    }

    private EventRepository.OnSimpleListener eventDone(String message) {
        return new EventRepository.OnSimpleListener() {
            @Override
            public void onSuccess() {
                onActionDone(message);
            }

            @Override
            public void onError(String error) {
                setError(error);
            }
        };
    }

    private AnnouncementRepository.OnSimpleListener announcementDone(String message) {
        return new AnnouncementRepository.OnSimpleListener() {
            @Override
            public void onSuccess() {
                onActionDone(message);
            }

            @Override
            public void onError(String error) {
                setError(error);
            }
        };
    }

    private void onActionDone(String message) {
        successMessage.setValue(new Event<>(message));
        reload();
    }
}
