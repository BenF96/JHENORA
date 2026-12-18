package com.campus.campusmate.adapters;

import android.content.Context;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.StyleSpan;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageView;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.models.User;
import com.campus.campusmate.models.UserActivity;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.DateUtils;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/** Rows of the admin Activity log: "Juan Dela Cruz viewed announcement "…"", who, and when. */
public class ActivityLogAdapter extends RecyclerView.Adapter<ActivityLogAdapter.ViewHolder> {

    /** Tapped entry; only view entries (which point at a post) are reported. */
    public interface OnEntryClickListener {
        void onEntryClick(UserActivity entry);
    }

    private final Context context;
    private final List<UserActivity> entries = new ArrayList<>();
    private OnEntryClickListener listener;

    public ActivityLogAdapter(Context context) {
        this.context = context;
    }

    public void setListener(OnEntryClickListener listener) {
        this.listener = listener;
    }

    public void submitList(List<UserActivity> newEntries) {
        entries.clear();
        if (newEntries != null) entries.addAll(newEntries);
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public ViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View v = LayoutInflater.from(context).inflate(R.layout.item_activity_log, parent, false);
        return new ViewHolder(v);
    }

    @Override
    public void onBindViewHolder(@NonNull ViewHolder holder, int position) {
        UserActivity e = entries.get(position);
        User u = e.getUser();
        String name = displayName(u);

        holder.tvInitials.setText(initials(u, name));
        holder.tvSummary.setText(summary(e, name));
        holder.tvDetails.setText(details(u));
        holder.tvTime.setText(DateUtils.getRelativeTime(e.getCreatedAt()));
        holder.ivAction.setImageResource(iconFor(e.getAction()));

        boolean clickable = e.isView() && e.getTargetId() != null;
        holder.itemView.setOnClickListener(clickable && listener != null
                ? v -> listener.onEntryClick(e) : null);
        holder.itemView.setClickable(clickable);
    }

    /** The sentence, with the person's name in bold. */
    private CharSequence summary(UserActivity e, String name) {
        String title = e.getTargetTitle() != null && !e.getTargetTitle().isEmpty()
                ? e.getTargetTitle() : context.getString(R.string.activity_deleted_post);
        String text;
        switch (e.getAction() != null ? e.getAction() : "") {
            case UserActivity.ACTION_LOGIN:
                text = context.getString(R.string.activity_login, name);
                break;
            case UserActivity.ACTION_LOGOUT:
                text = context.getString(R.string.activity_logout, name);
                break;
            case UserActivity.ACTION_VIEW_EVENT:
                text = context.getString(R.string.activity_view_event, name, title);
                break;
            case UserActivity.ACTION_VIEW_ANNOUNCEMENT:
            default:
                text = context.getString(R.string.activity_view_announcement, name, title);
                break;
        }
        SpannableStringBuilder sb = new SpannableStringBuilder(text);
        int start = text.indexOf(name);
        if (start >= 0 && !name.isEmpty()) {
            sb.setSpan(new StyleSpan(android.graphics.Typeface.BOLD), start, start + name.length(),
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        }
        return sb;
    }

    private static int iconFor(@Nullable String action) {
        if (UserActivity.ACTION_LOGIN.equals(action)) return R.drawable.ic_login;
        if (UserActivity.ACTION_LOGOUT.equals(action)) return R.drawable.ic_logout;
        if (UserActivity.ACTION_VIEW_EVENT.equals(action)) return R.drawable.ic_events;
        return R.drawable.ic_announcements;
    }

    private String displayName(@Nullable User u) {
        if (u == null) return context.getString(R.string.viewers_unknown_user);
        String name = u.getFullName();
        if (!name.isEmpty()) return name;
        return u.getEmail() != null ? u.getEmail() : context.getString(R.string.viewers_unknown_user);
    }

    /** "BSIT · 3rd Year · Block A" for students; title/role and department for others. */
    private String details(@Nullable User u) {
        if (u == null) return "";
        List<String> parts = new ArrayList<>();
        if (Constants.ROLE_STUDENT.equals(u.getRole())) {
            addIfPresent(parts, u.getDepartment());
            addIfPresent(parts, u.getYearLevel());
            if (u.getBlock() != null && !u.getBlock().trim().isEmpty()) {
                parts.add(context.getString(R.string.viewers_block, u.getBlock().trim()));
            }
        } else {
            addIfPresent(parts, u.getDisplayRole());
            addIfPresent(parts, u.getDepartment());
        }
        return String.join(" · ", parts);
    }

    private static void addIfPresent(List<String> parts, @Nullable String value) {
        if (value != null && !value.trim().isEmpty()) parts.add(value.trim());
    }

    private static String initials(@Nullable User u, String fallback) {
        StringBuilder sb = new StringBuilder();
        if (u != null) {
            if (u.getFirstName() != null && !u.getFirstName().trim().isEmpty()) sb.append(u.getFirstName().trim().charAt(0));
            if (u.getLastName() != null && !u.getLastName().trim().isEmpty()) sb.append(u.getLastName().trim().charAt(0));
        }
        if (sb.length() == 0 && !fallback.isEmpty()) sb.append(fallback.charAt(0));
        return sb.toString().toUpperCase(Locale.getDefault());
    }

    @Override
    public int getItemCount() {
        return entries.size();
    }

    static class ViewHolder extends RecyclerView.ViewHolder {
        final TextView tvInitials;
        final ImageView ivAction;
        final TextView tvSummary;
        final TextView tvDetails;
        final TextView tvTime;

        ViewHolder(@NonNull View itemView) {
            super(itemView);
            tvInitials = itemView.findViewById(R.id.tv_initials);
            ivAction = itemView.findViewById(R.id.iv_action);
            tvSummary = itemView.findViewById(R.id.tv_summary);
            tvDetails = itemView.findViewById(R.id.tv_details);
            tvTime = itemView.findViewById(R.id.tv_time);
        }
    }
}
