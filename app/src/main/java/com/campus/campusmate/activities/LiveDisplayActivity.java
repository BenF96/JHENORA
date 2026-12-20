package com.campus.campusmate.activities;

import com.campus.campusmate.services.LiveUpdates;
import android.animation.ObjectAnimator;
import android.content.Intent;
import android.graphics.drawable.Drawable;
import android.os.Handler;
import android.os.Looper;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.TypedValue;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewTreeObserver;
import android.view.WindowManager;
import android.widget.TextView;
import android.view.animation.AlphaAnimation;
import android.view.animation.Animation;

import androidx.activity.OnBackPressedCallback;
import androidx.constraintlayout.widget.ConstraintLayout;
import androidx.lifecycle.ViewModelProvider;

import com.bumptech.glide.Glide;
import com.bumptech.glide.load.DataSource;
import com.bumptech.glide.load.engine.GlideException;
import com.bumptech.glide.load.resource.drawable.DrawableTransitionOptions;
import com.bumptech.glide.request.RequestListener;
import com.bumptech.glide.request.target.Target;
import com.campus.campusmate.R;
import com.campus.campusmate.base.BaseActivity;
import com.campus.campusmate.databinding.ActivityLiveDisplayBinding;
import com.campus.campusmate.databinding.ItemLiveDisplayCardBinding;
import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.Event;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.DateUtils;
import com.campus.campusmate.utils.DepartmentLogos;
import com.campus.campusmate.viewmodels.AuthViewModel;
import com.campus.campusmate.viewmodels.LiveDisplayViewModel;
import com.google.android.material.dialog.MaterialAlertDialogBuilder;

import java.util.ArrayList;
import java.util.List;

import timber.log.Timber;

/**
 * Kiosk digital-signage screen: a single always-visible card that rotates through a merged
 * Announcements+Events feed, alternating between the two types tick to tick. Each card's
 * tv_type badge names which kind of post is currently showing.
 *
 * <p>"Time bomb": neither list is trusted as-is on every tick — {@link #liveAnnouncements()}
 * and {@link #liveEvents()} drop anything out of date first (an announcement past its own
 * event_date, or one with no event_date set past {@link Constants#LIVE_DISPLAY_ANNOUNCEMENT_MAX_AGE_MS}
 * since it was posted; an event past its own end date), so stale posts age out of the
 * rotation on their own without any admin cleanup.
 *
 * <p>A description too long to fit its card auto-scrolls instead of being cut off (see
 * {@link #settleContentAndSchedule}), and that card's dwell time stretches to match, so a long
 * description is always fully readable rather than truncated to fit a fixed slide duration.
 */
public class LiveDisplayActivity extends BaseActivity<ActivityLiveDisplayBinding> {

    /** Title text size at rest (matches tv_title's android:textSize). */
    private static final float TITLE_MAX_SP = 18f;
    /** Smallest size a very long title is shrunk to; it still wraps in full below this. */
    private static final float TITLE_MIN_SP = 12f;
    /** Share of the card's content column the title may take before it starts shrinking. */
    private static final float TITLE_MAX_HEIGHT_FRACTION = 0.4f;
    /** Last-resort size for an old, over-long title (from before the length limit) that
     *  wouldn't otherwise fit above the author/date row. */
    private static final float TITLE_FLOOR_SP = 9f;

    private LiveDisplayViewModel viewModel;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    /** One instance, so a pending slide change can be cancelled and rescheduled. */
    private final Runnable nextSlide = this::updateCard;
    /** Bumped for every card shown, so layout callbacks for an earlier card are dropped. */
    private int slideGeneration = 0;
    /** Badge row height the current card was laid out with; -1 while a new card settles. */
    private int fittedBadgesHeight = -1;
    private List<Announcement> announcements = new ArrayList<>();
    private List<Event> events = new ArrayList<>();
    private int announcementIndex = 0;
    private int eventIndex = 0;
    private int slideTick = 0;
    private ObjectAnimator timerAnimator;
    private ObjectAnimator scrollAnimator;

    @Override
    protected ActivityLiveDisplayBinding inflateBinding(LayoutInflater inflater) {
        return ActivityLiveDisplayBinding.inflate(inflater);
    }

    @Override
    protected void setupViews() {
        viewModel = new ViewModelProvider(this).get(LiveDisplayViewModel.class);

        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        applyFullscreen();

        binding.btnBack.setOnClickListener(v -> handleBack());
        watchBadgeHeight(binding.cardDisplay);
        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                handleBack();
            }
        });

        startClock();
        startDataRefresh();
        startSlideShow();
        // Live: reload when this data changes anywhere (another device, an admin, etc).
        LiveUpdates.observe(this, () -> viewModel.loadData(),
                LiveUpdates.TABLE_ANNOUNCEMENTS, LiveUpdates.TABLE_EVENTS);
    }

    /**
     * Back from the header button or the system gesture. An admin previewing the display just
     * returns to the dashboard. The dedicated live_display account has nothing behind this
     * screen (login cleared the task), so backing out would only close the app and the splash
     * would reopen the display. Instead, after a confirmation, it logs out to the login screen.
     */
    private void handleBack() {
        if (!session.isLiveDisplay()) {
            finish();
            return;
        }
        new MaterialAlertDialogBuilder(this)
                .setTitle(R.string.live_display_exit_title)
                .setMessage(R.string.live_display_exit_msg)
                .setNegativeButton(R.string.btn_cancel, (d, w) -> applyFullscreen())
                .setPositiveButton(R.string.btn_logout, (d, w) -> logoutToLogin())
                .setOnCancelListener(d -> applyFullscreen())
                .show();
    }

    private void logoutToLogin() {
        new ViewModelProvider(this).get(AuthViewModel.class).logout();
        Intent intent = new Intent(this, LoginActivity.class);
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        startActivity(intent);
        finish();
    }

    @Override
    protected void setupObservers() {
        viewModel.announcements.observe(this, list -> {
            if (list != null) announcements = list;
        });

        viewModel.events.observe(this, list -> {
            if (list != null) events = list;
        });
    }

    private void applyFullscreen() {
        View decorView = getWindow().getDecorView();
        decorView.setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        );
    }

    private final Runnable clockRunnable = new Runnable() {
        @Override
        public void run() {
            long now = System.currentTimeMillis();
            binding.tvClock.setText(DateUtils.formatTime(now));
            binding.tvDate.setText(DateUtils.formatDate(now));
            mainHandler.postDelayed(this, 1000);
        }
    };

    private void startClock() {
        mainHandler.post(clockRunnable);
    }

    private void startDataRefresh() {
        Runnable refreshTask = new Runnable() {
            @Override
            public void run() {
                viewModel.loadData();
                mainHandler.postDelayed(this, Constants.LIVE_DISPLAY_REFRESH_INTERVAL_MS);
            }
        };
        mainHandler.post(refreshTask);
    }

    /** Not a fixed-interval loop: a card whose description needs to auto-scroll schedules its
     *  own next tick further out (see {@link #settleContentAndSchedule}) instead of always
     *  waiting {@link Constants#LIVE_DISPLAY_SLIDE_INTERVAL_MS}, so the reader always gets
     *  enough time to reach the bottom before the card rotates out. */
    private void startSlideShow() {
        mainHandler.postDelayed(nextSlide, 2000);
    }

    /** The "time bomb" here: an announcement with a real event_date (set via
     *  CreateAnnouncementActivity's date/time picker) expires once that date passes — the
     *  same author-set-expiry logic as {@link #liveEvents()}. One without it (an old row from
     *  before event_date existed, or a general FYI with no specific date) instead ages out
     *  {@link Constants#LIVE_DISPLAY_ANNOUNCEMENT_MAX_AGE_MS} after it was posted. */
    private List<Announcement> liveAnnouncements() {
        long cutoff = System.currentTimeMillis() - Constants.LIVE_DISPLAY_ANNOUNCEMENT_MAX_AGE_MS;
        List<Announcement> live = new ArrayList<>();
        for (Announcement a : announcements) {
            boolean expired = a.getEventDate() > 0 ? a.isPast() : a.getCreatedAt() < cutoff;
            if (!expired) live.add(a);
        }
        return live;
    }

    /** Events past their own end date are the "time bomb" here — {@link Event#isPast()} is
     *  the author-set expiry, so no separate age threshold is needed. */
    private List<Event> liveEvents() {
        List<Event> live = new ArrayList<>();
        for (Event e : events) {
            if (!e.isPast()) live.add(e);
        }
        return live;
    }

    private void updateCard() {
        ItemLiveDisplayCardBinding card = binding.cardDisplay;
        List<Announcement> liveAnnouncements = liveAnnouncements();
        List<Event> liveEvents = liveEvents();

        if (liveAnnouncements.isEmpty() && liveEvents.isEmpty()) {
            showEmpty(card, "No announcements or events yet");
            if (timerAnimator != null) timerAnimator.cancel();
            if (scrollAnimator != null) scrollAnimator.cancel();
            mainHandler.postDelayed(nextSlide, Constants.LIVE_DISPLAY_SLIDE_INTERVAL_MS);
            return;
        }

        // Alternate type tick to tick, falling back to whichever type actually has content.
        slideTick++;
        boolean preferAnnouncement = slideTick % 2 == 0;
        boolean useAnnouncement = preferAnnouncement ? !liveAnnouncements.isEmpty() : liveEvents.isEmpty();

        if (useAnnouncement) {
            int index = announcementIndex % liveAnnouncements.size();
            announcementIndex++;
            showAnnouncementCard(card, liveAnnouncements.get(index));
        } else {
            int index = eventIndex % liveEvents.size();
            eventIndex++;
            showEventCard(card, liveEvents.get(index));
        }
    }

    private void showAnnouncementCard(ItemLiveDisplayCardBinding card, Announcement a) {
        fadeSwap(card.layoutPopulated, () -> {
            card.layoutEmpty.setVisibility(View.GONE);
            card.tvType.setText("ANNOUNCEMENT");
            card.tvTitle.setText(a.getTitle());
            card.tvContent.setText(a.getWhat() != null ? a.getWhat() : "");
            card.tvAuthor.setText("By " + (a.getAuthorName() != null ? a.getAuthorName() : "Unknown"));
            setBadges(card, a.getDepartment(), Announcement.VISIBILITY_GENERAL.equals(a.getVisibility()));
            card.tvDate.setText(DateUtils.formatDate(a.getCreatedAt()));
            loadImage(card, a.getImageUrl());
            settleContentAndSchedule(card);
        });
    }

    private void showEventCard(ItemLiveDisplayCardBinding card, Event e) {
        fadeSwap(card.layoutPopulated, () -> {
            card.layoutEmpty.setVisibility(View.GONE);
            card.tvType.setText("EVENT");
            card.tvTitle.setText(e.getTitle());
            card.tvContent.setText(e.getWhat() != null ? e.getWhat() : "");
            card.tvAuthor.setText("By " + (e.getAuthorName() != null ? e.getAuthorName() : "Unknown"));
            setBadges(card, e.getDepartment(), Event.VISIBILITY_GENERAL.equals(e.getVisibility()));
            card.tvDate.setText(e.getStartDate() > 0 ? DateUtils.formatDate(e.getStartDate()) : "");
            loadImage(card, e.getImageUrl());
            settleContentAndSchedule(card);
        });
    }

    /** tv_dept always names the poster's actual department (BSIT/BTLED/BSED — every post has
     *  one regardless of scope), hidden only if it's somehow unset. tv_scope adds a "General"
     *  badge alongside it for General-visibility posts, so a reader can tell both who posted
     *  it and whether it's campus-wide or department-only at a glance. */
    private void setBadges(ItemLiveDisplayCardBinding card, String department, boolean isGeneral) {
        boolean hasDept = department != null && !department.isEmpty();
        card.tvDept.setText(hasDept ? department : "");
        card.tvDept.setVisibility(hasDept ? View.VISIBLE : View.GONE);
        DepartmentLogos.bind(card.tvDept, department);
        card.tvScope.setVisibility(isGeneral ? View.VISIBLE : View.GONE);
    }

    /** The description sits in a scroll box whose height is whatever's left between the title
     *  and the author/date row, which varies with title length and screen size. Once laid out,
     *  this measures whether the full description actually fits: if not, it auto-scrolls from
     *  top to bottom (with a pause at each end to read) instead of ellipsizing, and — since
     *  that takes longer than a normal slide — extends this card's dwell time so the scroll
     *  can actually finish being read before the card rotates out. Either way, it's also what
     *  starts (or restarts) this card's progress-bar timer and schedules the next tick, since
     *  only here is the true dwell time known. */
    private void settleContentAndSchedule(ItemLiveDisplayCardBinding card) {
        int gen = ++slideGeneration;
        fittedBadgesHeight = -1; // badge changes for this new card are handled by the fit below
        card.scrollContent.scrollTo(0, 0);
        card.scrollContent.post(() -> {
            if (gen == slideGeneration) fitTitleAndSchedule(card, gen);
        });
    }

    /**
     * The department badge's logo loads in the background and can make the badge row a
     * little taller after the card was measured, leaving the description box's scroll
     * distance stale. When the row changes height, fit and measure again.
     */
    private void watchBadgeHeight(ItemLiveDisplayCardBinding card) {
        card.rowBadges.addOnLayoutChangeListener((v, left, top, right, bottom,
                                                  oldLeft, oldTop, oldRight, oldBottom) -> {
            if (fittedBadgesHeight < 0 || bottom - top == fittedBadgesHeight) return;
            int gen = slideGeneration;
            v.post(() -> {
                if (gen == slideGeneration && fittedBadgesHeight >= 0) fitTitleAndSchedule(card, gen);
            });
        });
    }

    /** Fits the title to the laid-out card, then measures the description and schedules the
     *  next slide. Safe to call again for the same card: it replaces the pending slide change. */
    private void fitTitleAndSchedule(ItemLiveDisplayCardBinding card, int gen) {
        mainHandler.removeCallbacks(nextSlide);
        fittedBadgesHeight = card.rowBadges.getHeight();
        if (fitTitle(card)) {
            // The title changed size, so the description box's height is stale: wait for
            // the next layout pass before measuring its overflow.
            card.scrollContent.getViewTreeObserver().addOnPreDrawListener(
                    new ViewTreeObserver.OnPreDrawListener() {
                        @Override
                        public boolean onPreDraw() {
                            card.scrollContent.getViewTreeObserver().removeOnPreDrawListener(this);
                            if (gen == slideGeneration) {
                                fittedBadgesHeight = card.rowBadges.getHeight();
                                measureContentAndSchedule(card);
                            }
                            return true;
                        }
                    });
            card.tvTitle.requestLayout();
        } else {
            measureContentAndSchedule(card);
        }
    }

    /**
     * Keeps the whole title visible and intact: it is never ellipsized or cut, and words are
     * never split mid-word when that can be avoided. The title spans the full width of the
     * content column, with the badges on a compact row below it. It gets the largest size
     * from {@link #TITLE_MAX_SP} down to {@link #TITLE_MIN_SP} at which the header (title
     * plus badge row) takes at most {@link #TITLE_MAX_HEIGHT_FRACTION} of the column and its
     * longest word fits on one line. If none does, it shrinks (down to
     * {@link #TITLE_FLOOR_SP}) until the header fits above the author/date row, so the title
     * never runs into the footer or past the card's edge.
     *
     * @return true if the title's size changed (so a relayout is pending)
     */
    private boolean fitTitle(ItemLiveDisplayCardBinding card) {
        TextView title = card.tvTitle;
        CharSequence text = title.getText();
        View column = (View) title.getParent();
        int columnWidth = column.getWidth() - column.getPaddingLeft() - column.getPaddingRight();
        int columnHeight = column.getHeight() - column.getPaddingTop() - column.getPaddingBottom();
        if (text == null || text.length() == 0 || columnWidth <= 0 || columnHeight <= 0) return false;

        int width = columnWidth - title.getTotalPaddingLeft() - title.getTotalPaddingRight();
        ConstraintLayout.LayoutParams badgesLp = (ConstraintLayout.LayoutParams) card.rowBadges.getLayoutParams();
        int badgeRow = card.rowBadges.getHeight() + badgesLp.topMargin;
        // Everything below the header: description box margins, author/date row, progress bar.
        ConstraintLayout.LayoutParams scrollLp = (ConstraintLayout.LayoutParams) card.scrollContent.getLayoutParams();
        ConstraintLayout.LayoutParams metaLp = (ConstraintLayout.LayoutParams) card.rowMeta.getLayoutParams();
        int footer = scrollLp.topMargin + scrollLp.bottomMargin
                + card.rowMeta.getHeight() + metaLp.bottomMargin + card.progressSlide.getHeight();

        int preferredHeight = (int) (columnHeight * TITLE_MAX_HEIGHT_FRACTION) - badgeRow;
        float sp = largestFittingSp(title, text, width, preferredHeight, TITLE_MIN_SP, true);
        if (sp < 0) {
            // Too long for the preferred share: give it whatever room is left above the
            // footer, keeping words whole if any size allows it.
            int hardMax = columnHeight - footer - badgeRow;
            sp = largestFittingSp(title, text, width, hardMax, TITLE_FLOOR_SP, true);
            if (sp < 0) sp = largestFittingSp(title, text, width, hardMax, TITLE_FLOOR_SP, false);
            if (sp < 0) sp = TITLE_FLOOR_SP;
        }

        float px = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, sp, getResources().getDisplayMetrics());
        if (Math.abs(title.getTextSize() - px) <= 0.5f) return false;
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        return true;
    }

    /**
     * The largest whole sp from {@link #TITLE_MAX_SP} down to {@code minSp} at which
     * {@code text}, wrapped to {@code width}, is at most {@code maxHeight} tall (and, with
     * {@code wholeWords}, its longest word fits on one line); -1 if none does.
     */
    private float largestFittingSp(TextView title, CharSequence text, int width, int maxHeight,
                                   float minSp, boolean wholeWords) {
        if (width <= 0 || maxHeight <= 0) return -1;
        TextPaint paint = new TextPaint(title.getPaint());
        String[] words = text.toString().trim().split("\\s+");
        for (float sp = TITLE_MAX_SP; sp >= minSp; sp -= 1f) {
            paint.setTextSize(TypedValue.applyDimension(
                    TypedValue.COMPLEX_UNIT_SP, sp, getResources().getDisplayMetrics()));
            if (wholeWords && longestWordWidth(paint, words) > width) continue;
            StaticLayout layout = StaticLayout.Builder
                    .obtain(text, 0, text.length(), paint, width)
                    .setBreakStrategy(title.getBreakStrategy())
                    .setHyphenationFrequency(title.getHyphenationFrequency())
                    .setLineSpacing(title.getLineSpacingExtra(), title.getLineSpacingMultiplier())
                    .setIncludePad(title.getIncludeFontPadding())
                    .build();
            if (layout.getHeight() <= maxHeight) return sp;
        }
        return -1;
    }

    private static float longestWordWidth(TextPaint paint, String[] words) {
        float widest = 0;
        for (String word : words) widest = Math.max(widest, paint.measureText(word));
        return widest;
    }

    /** Measures whether the description overflows its box, starts the auto-scroll if so,
     *  and schedules the next slide after the resulting dwell time. */
    private void measureContentAndSchedule(ItemLiveDisplayCardBinding card) {
        mainHandler.removeCallbacks(nextSlide); // never leave two slide changes queued
        if (scrollAnimator != null) scrollAnimator.cancel();

        int overflow = card.tvContent.getHeight() - card.scrollContent.getHeight();
        long dwellMs = Constants.LIVE_DISPLAY_SLIDE_INTERVAL_MS;

        if (overflow > 0) {
            float pxPerSec = Constants.LIVE_DISPLAY_SCROLL_DP_PER_SEC
                    * getResources().getDisplayMetrics().density;
            long scrollDurationMs = (long) (overflow / pxPerSec * 1000);
            dwellMs = Math.max(dwellMs, Constants.LIVE_DISPLAY_SCROLL_HOLD_TOP_MS
                    + scrollDurationMs + Constants.LIVE_DISPLAY_SCROLL_HOLD_BOTTOM_MS);

            scrollAnimator = ObjectAnimator.ofInt(card.scrollContent, "scrollY", 0, overflow);
            scrollAnimator.setStartDelay(Constants.LIVE_DISPLAY_SCROLL_HOLD_TOP_MS);
            scrollAnimator.setDuration(scrollDurationMs);
            scrollAnimator.start();
        }

        restartTimer(card, dwellMs);
        mainHandler.postDelayed(nextSlide, dwellMs);
    }

    private void showEmpty(ItemLiveDisplayCardBinding card, String message) {
        // Drop any fit/measure still pending for the card that was showing.
        slideGeneration++;
        fittedBadgesHeight = -1;
        card.tvEmpty.setText(message);
        card.layoutEmpty.setVisibility(View.VISIBLE);
        card.layoutPopulated.setVisibility(View.GONE);
    }

    private void loadImage(ItemLiveDisplayCardBinding card, String imageUrl) {
        if (imageUrl == null || imageUrl.isEmpty()) {
            // No image on this item: clear any previous slide's image rather than leaving it
            // showing stale, so an empty item never looks like a failed load for this one.
            Glide.with(this).clear(card.ivImage);
            card.ivImage.setImageResource(0);
            return;
        }
        Glide.with(this)
                .load(imageUrl)
                // The target ImageView sits several 0dp/layout_weight levels deep (card ->
                // <include> override -> card view -> image frame); its first-ever measured size
                // can be a stale/transient tiny value, which Glide would otherwise cache a
                // decode at permanently. Decoding at the image's real resolution sidesteps that.
                .override(Target.SIZE_ORIGINAL)
                .transition(DrawableTransitionOptions.withCrossFade())
                .listener(new RequestListener<Drawable>() {
                    @Override
                    public boolean onLoadFailed(GlideException e, Object model, Target<Drawable> target,
                                                 boolean isFirstResource) {
                        Timber.w(e, "Live Display: failed to load image %s", imageUrl);
                        return false;
                    }

                    @Override
                    public boolean onResourceReady(Drawable resource, Object model, Target<Drawable> target,
                                                    DataSource dataSource, boolean isFirstResource) {
                        Timber.d("Live Display: loaded image %s (%dx%d) from %s", imageUrl,
                                resource.getIntrinsicWidth(), resource.getIntrinsicHeight(), dataSource);
                        return false;
                    }
                })
                .into(card.ivImage);
    }

    /** Fades {@code target} out, runs {@code applyChanges} (swap in the new slide's content and
     *  make it visible if it was showing the empty state), then fades it back in. */
    private void fadeSwap(View target, Runnable applyChanges) {
        target.setVisibility(View.VISIBLE);

        Animation fadeOut = new AlphaAnimation(target.getAlpha(), 0);
        fadeOut.setDuration(300);
        fadeOut.setAnimationListener(new Animation.AnimationListener() {
            @Override
            public void onAnimationStart(Animation animation) {}
            @Override
            public void onAnimationRepeat(Animation animation) {}
            @Override
            public void onAnimationEnd(Animation animation) {
                applyChanges.run();
                Animation fadeIn = new AlphaAnimation(0, 1);
                fadeIn.setDuration(300);
                fadeIn.setFillAfter(true);
                target.startAnimation(fadeIn);
            }
        });
        target.startAnimation(fadeOut);
    }

    private void restartTimer(ItemLiveDisplayCardBinding card, long durationMs) {
        if (timerAnimator != null) timerAnimator.cancel();

        card.progressSlide.setProgress(0);
        timerAnimator = ObjectAnimator.ofInt(card.progressSlide, "progress", 0, 100);
        timerAnimator.setDuration(durationMs);
        timerAnimator.start();
    }

    @Override
    protected void onResume() {
        super.onResume();
        applyFullscreen();
    }

    @Override
    protected void onDestroy() {
        super.onDestroy();
        mainHandler.removeCallbacksAndMessages(null);
        if (timerAnimator != null) timerAnimator.cancel();
        if (scrollAnimator != null) scrollAnimator.cancel();
    }
}
