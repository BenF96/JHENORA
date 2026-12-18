package com.campus.campusmate.adapters;

import android.content.Context;
import android.graphics.Typeface;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.core.content.ContextCompat;
import androidx.core.view.ViewCompat;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;

import java.util.ArrayList;
import java.util.List;

/**
 * Month grid for the Calendar screen's dropdown (Google Calendar style): seven columns,
 * one cell per day, with blank leading cells so the 1st lands under its weekday. Days that
 * carry an announcement or event are highlighted and marked with a dot per type.
 */
public class CalendarMonthAdapter extends RecyclerView.Adapter<CalendarMonthAdapter.ViewHolder> {

    /** Receives the start-of-day timestamp of a tapped day. */
    public interface OnDayClickListener {
        void onDayClick(long dayTimestamp);
    }

    /** One grid cell. A blank cell (before the 1st of the month) has {@code dayOfMonth == 0}. */
    public static class MonthDay {
        public final long timestamp;
        public final int dayOfMonth;
        public final boolean hasEvent;
        public final boolean hasAnnouncement;
        public final boolean isToday;

        public MonthDay(long timestamp, int dayOfMonth, boolean hasEvent,
                        boolean hasAnnouncement, boolean isToday) {
            this.timestamp = timestamp;
            this.dayOfMonth = dayOfMonth;
            this.hasEvent = hasEvent;
            this.hasAnnouncement = hasAnnouncement;
            this.isToday = isToday;
        }

        /** A leading empty cell. */
        public static MonthDay blank() {
            return new MonthDay(0, 0, false, false, false);
        }

        boolean isBlank() {
            return dayOfMonth == 0;
        }

        boolean hasContent() {
            return hasEvent || hasAnnouncement;
        }
    }

    private final Context context;
    private final List<MonthDay> days = new ArrayList<>();
    private long selectedDay;
    private OnDayClickListener listener;

    public CalendarMonthAdapter(Context context) {
        this.context = context;
    }

    public void setListener(OnDayClickListener listener) {
        this.listener = listener;
    }

    /** Replaces the grid with {@code newDays} and marks {@code selected} (start of day). */
    public void submit(List<MonthDay> newDays, long selected) {
        days.clear();
        days.addAll(newDays);
        selectedDay = selected;
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public ViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View v = LayoutInflater.from(context).inflate(R.layout.item_calendar_month_day, parent, false);
        return new ViewHolder(v);
    }

    @Override
    public void onBindViewHolder(@NonNull ViewHolder holder, int position) {
        MonthDay day = days.get(position);
        if (day.isBlank()) {
            holder.tvDay.setText("");
            holder.tvDay.setBackground(null);
            holder.dotEvent.setVisibility(View.GONE);
            holder.dotAnnouncement.setVisibility(View.GONE);
            holder.itemView.setOnClickListener(null);
            holder.itemView.setClickable(false);
            holder.itemView.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            return;
        }

        boolean selected = day.timestamp == selectedDay;
        holder.tvDay.setText(String.valueOf(day.dayOfMonth));

        int background;
        int textColor;
        if (selected) {
            background = R.drawable.bg_cal_day_selected;
            textColor = R.color.m3_on_primary;
        } else if (day.isToday) {
            background = day.hasContent() ? R.drawable.bg_cal_day_today_highlight : R.drawable.bg_cal_day_today;
            textColor = R.color.m3_primary;
        } else if (day.hasContent()) {
            background = R.drawable.bg_cal_day_highlight;
            textColor = R.color.m3_primary;
        } else {
            background = 0;
            textColor = R.color.m3_on_surface;
        }
        holder.tvDay.setBackground(background != 0 ? ContextCompat.getDrawable(context, background) : null);
        holder.tvDay.setTextColor(ContextCompat.getColor(context, textColor));
        holder.tvDay.setTypeface(Typeface.create(holder.tvDay.getTypeface(),
                selected || day.isToday || day.hasContent() ? Typeface.BOLD : Typeface.NORMAL));

        holder.dotEvent.setVisibility(day.hasEvent ? View.VISIBLE : View.GONE);
        holder.dotAnnouncement.setVisibility(day.hasAnnouncement ? View.VISIBLE : View.GONE);
        ViewCompat.setBackgroundTintList(holder.dotEvent,
                ContextCompat.getColorStateList(context, R.color.cal_dot_event));
        ViewCompat.setBackgroundTintList(holder.dotAnnouncement,
                ContextCompat.getColorStateList(context, R.color.cal_dot_announcement));

        StringBuilder description = new StringBuilder(String.valueOf(day.dayOfMonth));
        if (day.hasEvent) description.append(", ").append(context.getString(R.string.calendar_legend_event));
        if (day.hasAnnouncement) description.append(", ").append(context.getString(R.string.calendar_legend_announcement));
        holder.itemView.setContentDescription(description);
        holder.itemView.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        holder.itemView.setSelected(selected);
        holder.itemView.setOnClickListener(v -> {
            if (listener != null) listener.onDayClick(day.timestamp);
        });
    }

    @Override
    public int getItemCount() {
        return days.size();
    }

    static class ViewHolder extends RecyclerView.ViewHolder {
        final TextView tvDay;
        final View dotEvent;
        final View dotAnnouncement;

        ViewHolder(@NonNull View itemView) {
            super(itemView);
            tvDay = itemView.findViewById(R.id.tv_day);
            dotEvent = itemView.findViewById(R.id.dot_event);
            dotAnnouncement = itemView.findViewById(R.id.dot_announcement);
        }
    }
}
