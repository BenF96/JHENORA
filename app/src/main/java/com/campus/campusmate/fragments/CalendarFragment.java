package com.campus.campusmate.fragments;

import com.campus.campusmate.services.LiveUpdates;
import android.content.Intent;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.core.content.ContextCompat;
import androidx.recyclerview.widget.GridLayoutManager;
import androidx.transition.AutoTransition;
import androidx.transition.TransitionManager;

import androidx.lifecycle.ViewModelProvider;
import androidx.recyclerview.widget.LinearLayoutManager;

import com.campus.campusmate.R;
import com.campus.campusmate.activities.AnnouncementDetailActivity;
import com.campus.campusmate.activities.EventDetailActivity;
import com.campus.campusmate.adapters.CalendarAgendaAdapter;
import com.campus.campusmate.adapters.CalendarAgendaItem;
import com.campus.campusmate.adapters.CalendarDateAdapter;
import com.campus.campusmate.adapters.CalendarMonthAdapter;
import com.campus.campusmate.base.BaseFragment;
import com.campus.campusmate.databinding.FragmentCalendarBinding;
import com.campus.campusmate.models.Announcement;
import com.campus.campusmate.models.Event;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.DateUtils;
import com.campus.campusmate.utils.SessionManager;
import com.campus.campusmate.viewmodels.AnnouncementViewModel;
import com.campus.campusmate.viewmodels.EventViewModel;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.Comparator;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * Calendar agenda screen. Announcements and Events are both surfaced here, linked
 * together in one day-by-day list: an event lands on the day it's scheduled for,
 * an announcement lands on its own date (or the day it was posted, for older rows).
 * <p>
 * Tapping the month name in the header opens a Google Calendar-style month dropdown
 * whose days with announcements/events are highlighted; tapping a day jumps the
 * date strip and agenda to it.
 */
public class CalendarFragment extends BaseFragment<FragmentCalendarBinding> {

    /** How many days (including today) the rolling date strip shows. */
    private static final int VISIBLE_DAYS = 14;

    private EventViewModel eventViewModel;
    private AnnouncementViewModel announcementViewModel;
    private CalendarDateAdapter dateAdapter;
    private CalendarAgendaAdapter agendaAdapter;
    private final List<CalendarDateAdapter.DateItem> dateItems = new ArrayList<>();
    private final List<CalendarAgendaItem> allItems = new ArrayList<>();
    private int selectedPosition = 0;
    private final SimpleDateFormat shortDateFormat = new SimpleDateFormat("MMM d", Locale.getDefault());
    private final SimpleDateFormat monthFormat = new SimpleDateFormat("MMMM", Locale.getDefault());
    private final SimpleDateFormat monthYearFormat = new SimpleDateFormat("MMMM yyyy", Locale.getDefault());

    private CalendarMonthAdapter monthAdapter;
    /** Start of the day whose agenda is shown; the source of truth for the date strip. */
    private long selectedDay;
    /** First day of the month the dropdown grid is showing. */
    private final Calendar displayedMonth = Calendar.getInstance();
    private boolean monthPickerOpen = false;
    private final Set<Long> eventDays = new HashSet<>();
    private final Set<Long> announcementDays = new HashSet<>();

    @Override
    protected FragmentCalendarBinding inflateBinding(LayoutInflater inflater, ViewGroup container) {
        return FragmentCalendarBinding.inflate(inflater, container, false);
    }

    @Override
    protected void setupViews() {
        eventViewModel = new ViewModelProvider(requireActivity()).get(EventViewModel.class);
        announcementViewModel = new ViewModelProvider(requireActivity()).get(AnnouncementViewModel.class);

        selectedDay = dayTimestamp(0);
        setMonth(displayedMonth, selectedDay);

        setupDateStrip();
        setupMonthPicker();
        setupAgendaList();
        updateMonthTitle();

        // Load fresh data on open rather than relying on Home having populated
        // these (shared, activity-scoped) view models first.
        loadFreshData();
        // Live: reload when this data changes anywhere (another device, an admin, etc).
        LiveUpdates.observe(getViewLifecycleOwner(), () -> loadFreshData(),
                LiveUpdates.TABLE_ANNOUNCEMENTS, LiveUpdates.TABLE_EVENTS);
    }

    private void loadFreshData() {
        String dept = new SessionManager(requireContext()).getUserDepartment();
        eventViewModel.loadApprovedEvents(dept);
        announcementViewModel.loadApprovedAnnouncements(dept);
    }

    @Override
    public void onResume() {
        super.onResume();
        // Covers returning from Create/Edit/Detail activities launched from a
        // tapped agenda card: the host Activity resumes (and so do we) even
        // while this tab is hidden.
        if (eventViewModel != null && announcementViewModel != null) loadFreshData();
    }

    @Override
    public void onHiddenChanged(boolean hidden) {
        super.onHiddenChanged(hidden);
        // MainActivity keeps bottom-nav tabs alive via show()/hide() rather than
        // recreating them, so this covers switching back to this tab (onResume
        // above only fires on Activity-level resume, e.g. returning from another
        // screen — not on a same-Activity show()/hide() tab switch).
        if (!hidden && eventViewModel != null && announcementViewModel != null) {
            loadFreshData();
        }
    }

    private void setupDateStrip() {
        dateAdapter = new CalendarDateAdapter(requireContext(), dateItems);
        dateAdapter.setListener(position -> {
            selectedPosition = position;
            selectedDay = dateItems.get(position).timestamp;
            dateAdapter.setSelectedPosition(position);
            binding.rvDates.smoothScrollToPosition(position);
            setMonth(displayedMonth, selectedDay);
            updateMonthTitle();
            if (monthPickerOpen) rebuildMonthGrid();
            refreshAgendaForSelectedDate();
        });
        binding.rvDates.setLayoutManager(new LinearLayoutManager(requireContext(), LinearLayoutManager.HORIZONTAL, false));
        binding.rvDates.setAdapter(dateAdapter);
    }

    private void setupMonthPicker() {
        monthAdapter = new CalendarMonthAdapter(requireContext());
        monthAdapter.setListener(day -> {
            selectDay(day);
            setMonthPickerOpen(false);
        });
        binding.rvMonth.setLayoutManager(new GridLayoutManager(requireContext(), 7));
        binding.rvMonth.setAdapter(monthAdapter);
        binding.rvMonth.setItemAnimator(null);

        buildWeekdayHeader();

        binding.btnMonthToggle.setOnClickListener(v -> setMonthPickerOpen(!monthPickerOpen));
        binding.btnPrevMonth.setOnClickListener(v -> shiftMonth(-1));
        binding.btnNextMonth.setOnClickListener(v -> shiftMonth(1));
        binding.btnToday.setOnClickListener(v -> selectDay(dayTimestamp(0)));
    }

    /** Weekday initials above the grid, starting on the locale's first day of the week. */
    private void buildWeekdayHeader() {
        binding.layoutWeekdays.removeAllViews();
        SimpleDateFormat dayInitial = new SimpleDateFormat("EEEEE", Locale.getDefault());
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.DAY_OF_WEEK, cal.getFirstDayOfWeek());
        for (int i = 0; i < 7; i++) {
            TextView tv = new TextView(requireContext());
            tv.setLayoutParams(new LinearLayout.LayoutParams(0,
                    ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
            tv.setGravity(Gravity.CENTER);
            tv.setText(dayInitial.format(cal.getTime()));
            tv.setTextColor(ContextCompat.getColor(requireContext(), R.color.m3_on_surface_variant));
            tv.setTextSize(12);
            binding.layoutWeekdays.addView(tv);
            cal.add(Calendar.DAY_OF_YEAR, 1);
        }
    }

    private void setMonthPickerOpen(boolean open) {
        if (open == monthPickerOpen) return;
        monthPickerOpen = open;
        if (open) {
            setMonth(displayedMonth, selectedDay);
            rebuildMonthGrid();
        }
        TransitionManager.beginDelayedTransition(binding.calendarRoot, new AutoTransition().setDuration(200));
        binding.layoutMonthPicker.setVisibility(open ? View.VISIBLE : View.GONE);
        binding.ivMonthArrow.animate().rotation(open ? 180f : 0f).setDuration(200).start();
        updateMonthTitle();
    }

    private void shiftMonth(int delta) {
        displayedMonth.add(Calendar.MONTH, delta);
        updateMonthTitle();
        rebuildMonthGrid();
    }

    /** Jumps the date strip, agenda and month grid to {@code day} (any time on that day). */
    private void selectDay(long day) {
        selectedDay = DateUtils.getStartOfDay(day);
        setMonth(displayedMonth, selectedDay);
        rebuildDateStrip();
        refreshAgendaForSelectedDate();
        if (monthPickerOpen) rebuildMonthGrid();
        updateMonthTitle();
    }

    /** Points {@code target} at the first day of the month containing {@code day}. */
    private static void setMonth(Calendar target, long day) {
        target.setTimeInMillis(day);
        target.set(Calendar.DAY_OF_MONTH, 1);
        target.set(Calendar.HOUR_OF_DAY, 0);
        target.set(Calendar.MINUTE, 0);
        target.set(Calendar.SECOND, 0);
        target.set(Calendar.MILLISECOND, 0);
    }

    /** Header shows the month in view, with the year when it isn't the current year. */
    private void updateMonthTitle() {
        if (binding == null) return;
        Date month = displayedMonth.getTime();
        boolean thisYear = displayedMonth.get(Calendar.YEAR) == Calendar.getInstance().get(Calendar.YEAR);
        binding.tvMonthTitle.setText((thisYear ? monthFormat : monthYearFormat).format(month));
        binding.tvPickerMonth.setText(monthYearFormat.format(month));
    }

    private void rebuildMonthGrid() {
        if (monthAdapter == null) return;
        List<CalendarMonthAdapter.MonthDay> cells = new ArrayList<>();
        Calendar cal = (Calendar) displayedMonth.clone();
        int leading = (cal.get(Calendar.DAY_OF_WEEK) - cal.getFirstDayOfWeek() + 7) % 7;
        for (int i = 0; i < leading; i++) cells.add(CalendarMonthAdapter.MonthDay.blank());

        long today = dayTimestamp(0);
        int daysInMonth = cal.getActualMaximum(Calendar.DAY_OF_MONTH);
        for (int d = 1; d <= daysInMonth; d++) {
            cal.set(Calendar.DAY_OF_MONTH, d);
            long day = DateUtils.getStartOfDay(cal.getTimeInMillis());
            cells.add(new CalendarMonthAdapter.MonthDay(day, d,
                    eventDays.contains(day), announcementDays.contains(day), day == today));
        }
        monthAdapter.submit(cells, selectedDay);
    }

    private void setupAgendaList() {
        agendaAdapter = new CalendarAgendaAdapter(requireContext());
        agendaAdapter.setListener(item -> {
            Intent intent = item.type == CalendarAgendaItem.Type.EVENT
                    ? new Intent(requireContext(), EventDetailActivity.class)
                    : new Intent(requireContext(), AnnouncementDetailActivity.class);
            String extraKey = item.type == CalendarAgendaItem.Type.EVENT
                    ? Constants.EXTRA_EVENT_ID : Constants.EXTRA_ANNOUNCEMENT_ID;
            intent.putExtra(extraKey, item.id);
            startActivity(intent);
        });
        binding.rvDayEvents.setAdapter(agendaAdapter);
    }

    @Override
    protected void setupObservers() {
        eventViewModel.events.observe(getViewLifecycleOwner(), list -> rebuildAgenda());
        announcementViewModel.announcements.observe(getViewLifecycleOwner(), list -> rebuildAgenda());
    }

    private long dayTimestamp(int offsetDays) {
        Calendar cal = Calendar.getInstance();
        cal.add(Calendar.DAY_OF_YEAR, offsetDays);
        return DateUtils.getStartOfDay(cal.getTimeInMillis());
    }

    private String labelFor(long day) {
        if (day == dayTimestamp(0)) return getString(R.string.calendar_today);
        if (day == dayTimestamp(1)) return getString(R.string.calendar_tomorrow);
        return shortDateFormat.format(new Date(day));
    }

    private void rebuildAgenda() {
        allItems.clear();

        List<Event> events = eventViewModel.events.getValue();
        if (events != null) {
            for (Event e : events) {
                if (e.getStartDate() > 0) allItems.add(CalendarAgendaItem.fromEvent(e));
            }
        }

        List<Announcement> announcements = announcementViewModel.announcements.getValue();
        if (announcements != null) {
            for (Announcement a : announcements) {
                allItems.add(CalendarAgendaItem.fromAnnouncement(a));
            }
        }

        eventDays.clear();
        announcementDays.clear();
        for (CalendarAgendaItem item : allItems) {
            (item.type == CalendarAgendaItem.Type.EVENT ? eventDays : announcementDays)
                    .add(item.dayTimestamp);
        }

        rebuildDateStrip();
        refreshAgendaForSelectedDate();
        if (monthPickerOpen) rebuildMonthGrid();
    }

    /**
     * Rolling strip of {@link #VISIBLE_DAYS} days: from today when the selected day falls in
     * that window, otherwise starting at the selected day (picked from the month dropdown).
     */
    private void rebuildDateStrip() {
        long today = dayTimestamp(0);
        long lastDefault = dayTimestamp(VISIBLE_DAYS - 1);
        long start = selectedDay >= today && selectedDay <= lastDefault ? today : selectedDay;

        dateItems.clear();
        Calendar cal = Calendar.getInstance();
        cal.setTimeInMillis(start);
        for (int i = 0; i < VISIBLE_DAYS; i++) {
            long day = DateUtils.getStartOfDay(cal.getTimeInMillis());
            dateItems.add(new CalendarDateAdapter.DateItem(day, labelFor(day), countItemsOnDay(day)));
            cal.add(Calendar.DAY_OF_YEAR, 1);
        }

        selectedPosition = 0;
        for (int i = 0; i < dateItems.size(); i++) {
            if (dateItems.get(i).timestamp == selectedDay) {
                selectedPosition = i;
                break;
            }
        }

        dateAdapter.submitList(dateItems);
        dateAdapter.setSelectedPosition(selectedPosition);
        binding.rvDates.scrollToPosition(selectedPosition);
    }

    private int countItemsOnDay(long day) {
        int count = 0;
        for (CalendarAgendaItem item : allItems) {
            if (DateUtils.isSameDay(item.dayTimestamp, day)) count++;
        }
        return count;
    }

    private void refreshAgendaForSelectedDate() {
        if (dateItems.isEmpty()) return;

        List<CalendarAgendaItem> filtered = new ArrayList<>();
        for (CalendarAgendaItem item : allItems) {
            if (DateUtils.isSameDay(item.dayTimestamp, selectedDay)) {
                filtered.add(item);
            }
        }
        Collections.sort(filtered, Comparator.comparingLong(i -> i.sortTimestamp));

        agendaAdapter.submitList(filtered);
        binding.tvNoEvents.setVisibility(filtered.isEmpty() ? View.VISIBLE : View.GONE);
    }
}
