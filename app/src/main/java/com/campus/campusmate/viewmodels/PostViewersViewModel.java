package com.campus.campusmate.viewmodels;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.lifecycle.MutableLiveData;
import androidx.lifecycle.ViewModel;

import com.campus.campusmate.models.PostView;
import com.campus.campusmate.models.User;
import com.campus.campusmate.repositories.PostViewRepository;
import com.campus.campusmate.utils.Constants;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Backs the admin Viewers screen: who opened a post, and which students in its audience
 * haven't yet. Both lists are loaded together and published as one {@link Report}.
 */
public class PostViewersViewModel extends ViewModel {

    /** Everything the Viewers screen shows, split three ways. */
    public static final class Report {
        /** Students who opened the post, most recent first. */
        @NonNull public final List<PostView> studentViewers;
        /** Students in the audience who haven't opened it, by name. Empty when not tracked. */
        @NonNull public final List<User> studentsNotViewed;
        /** Faculty, organization and admin viewers, most recent first. */
        @NonNull public final List<PostView> otherViewers;
        /** Approved students the post can reach; 0 when students can't see it (faculty-only). */
        public final int studentAudience;
        /** How many of {@link #studentAudience} have opened it. */
        public final int studentsReached;

        Report(@NonNull List<PostView> studentViewers, @NonNull List<User> studentsNotViewed,
               @NonNull List<PostView> otherViewers, int studentAudience, int studentsReached) {
            this.studentViewers = studentViewers;
            this.studentsNotViewed = studentsNotViewed;
            this.otherViewers = otherViewers;
            this.studentAudience = studentAudience;
            this.studentsReached = studentsReached;
        }

        /** Whether students are this post's audience at all (false for faculty-only posts). */
        public boolean tracksStudents() {
            return studentAudience > 0 || !studentsNotViewed.isEmpty() || !studentViewers.isEmpty();
        }
    }

    public final MutableLiveData<Report> report = new MutableLiveData<>();
    public final MutableLiveData<Boolean> isLoading = new MutableLiveData<>(false);
    public final MutableLiveData<String> error = new MutableLiveData<>();

    private final PostViewRepository repo = PostViewRepository.getInstance();
    /** Bumped per load so a slow, superseded load can't overwrite a newer one. */
    private int generation = 0;

    /**
     * Loads the viewers of a post and, unless it's faculty-only, the students it can reach.
     *
     * @param visibility  the post's visibility ({@link Constants#VISIBILITY_GENERAL} or department)
     * @param department  the post's department, used when it's department-only
     * @param authorRole  the post's author role; faculty posts have no student audience
     */
    public void load(String postType, String postId, @Nullable String visibility,
                     @Nullable String department, @Nullable String authorRole) {
        int gen = ++generation;
        isLoading.setValue(true);
        boolean studentsCanSee = !Constants.ROLE_FACULTY.equals(authorRole);
        String audienceDept = Constants.VISIBILITY_GENERAL.equals(visibility) ? null : department;

        repo.fetchViewers(postType, postId, new PostViewRepository.OnListListener<PostView>() {
            @Override
            public void onLoaded(List<PostView> viewers) {
                if (gen != generation) return;
                if (!studentsCanSee) {
                    publish(gen, viewers, new ArrayList<>(), false);
                    return;
                }
                repo.fetchStudentAudience(audienceDept, new PostViewRepository.OnListListener<User>() {
                    @Override
                    public void onLoaded(List<User> students) {
                        publish(gen, viewers, students, true);
                    }

                    @Override
                    public void onError(String message) {
                        fail(gen, message);
                    }
                });
            }

            @Override
            public void onError(String message) {
                fail(gen, message);
            }
        });
    }

    private void publish(int gen, List<PostView> viewers, List<User> audience, boolean trackStudents) {
        if (gen != generation) return;
        List<PostView> students = new ArrayList<>();
        List<PostView> others = new ArrayList<>();
        Set<String> viewedIds = new HashSet<>();
        for (PostView v : viewers) {
            User u = v.getUser();
            if (u != null && Constants.ROLE_STUDENT.equals(u.getRole())) {
                students.add(v);
            } else {
                others.add(v);
            }
            if (v.getUserId() != null) viewedIds.add(v.getUserId());
        }
        List<User> notViewed = new ArrayList<>();
        if (trackStudents) {
            for (User s : audience) {
                if (s.getUid() != null && !viewedIds.contains(s.getUid())) notViewed.add(s);
            }
        }
        // Reach is measured against the current audience only: a student who viewed and has
        // since changed department is still listed as a viewer but not counted as reached.
        int audienceSize = trackStudents ? audience.size() : 0;
        int reached = audienceSize - notViewed.size();
        report.postValue(new Report(students, notViewed, others, audienceSize, reached));
        isLoading.postValue(false);
    }

    private void fail(int gen, String message) {
        if (gen != generation) return;
        isLoading.postValue(false);
        error.postValue(message);
    }
}
