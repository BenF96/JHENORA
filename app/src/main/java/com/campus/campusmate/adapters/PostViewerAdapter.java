package com.campus.campusmate.adapters;

import android.content.Context;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.models.User;
import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.DateUtils;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * Rows for the admin Viewers screen. Each row is a person plus, for viewers, when they first
 * opened the post ({@code viewedAt} 0 = hasn't viewed).
 */
public class PostViewerAdapter extends RecyclerView.Adapter<PostViewerAdapter.ViewHolder> {

    /** One row: a person and when they viewed the post (0 if they haven't). */
    public static final class Row {
        @Nullable public final User user;
        public final long viewedAt;

        public Row(@Nullable User user, long viewedAt) {
            this.user = user;
            this.viewedAt = viewedAt;
        }
    }

    private final Context context;
    private final List<Row> rows = new ArrayList<>();

    public PostViewerAdapter(Context context) {
        this.context = context;
    }

    public void submitList(List<Row> newRows) {
        rows.clear();
        rows.addAll(newRows);
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public ViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View v = LayoutInflater.from(context).inflate(R.layout.item_post_viewer, parent, false);
        return new ViewHolder(v);
    }

    @Override
    public void onBindViewHolder(@NonNull ViewHolder holder, int position) {
        Row row = rows.get(position);
        User u = row.user;
        String name = u != null ? u.getFullName() : "";
        if (name.isEmpty()) {
            name = u != null && u.getEmail() != null ? u.getEmail() : context.getString(R.string.viewers_unknown_user);
        }
        holder.tvName.setText(name);
        holder.tvInitials.setText(initials(u, name));
        holder.tvDetails.setText(details(u));
        holder.tvViewedAt.setText(row.viewedAt > 0 ? DateUtils.getRelativeTime(row.viewedAt) : "");
        holder.tvViewedAt.setVisibility(row.viewedAt > 0 ? View.VISIBLE : View.GONE);
    }

    /** "BSIT · 3rd Year · Block A" for students; role (and department/org) for everyone else. */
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
            String role = u.getRole();
            if (role != null && !role.isEmpty()) {
                parts.add(role.substring(0, 1).toUpperCase(Locale.ROOT) + role.substring(1).replace('_', ' '));
            }
            addIfPresent(parts, Constants.ROLE_ORGANIZATION.equals(u.getRole())
                    ? u.getOrganizationName() : u.getDepartment());
        }
        return String.join(" · ", parts);
    }

    private static void addIfPresent(List<String> parts, @Nullable String value) {
        if (value != null && !value.trim().isEmpty()) parts.add(value.trim());
    }

    private static String initials(@Nullable User u, String fallbackName) {
        StringBuilder sb = new StringBuilder();
        if (u != null) {
            if (u.getFirstName() != null && !u.getFirstName().trim().isEmpty()) sb.append(u.getFirstName().trim().charAt(0));
            if (u.getLastName() != null && !u.getLastName().trim().isEmpty()) sb.append(u.getLastName().trim().charAt(0));
        }
        if (sb.length() == 0 && !fallbackName.isEmpty()) sb.append(fallbackName.charAt(0));
        return sb.toString().toUpperCase(Locale.getDefault());
    }

    @Override
    public int getItemCount() {
        return rows.size();
    }

    static class ViewHolder extends RecyclerView.ViewHolder {
        final TextView tvInitials;
        final TextView tvName;
        final TextView tvDetails;
        final TextView tvViewedAt;

        ViewHolder(@NonNull View itemView) {
            super(itemView);
            tvInitials = itemView.findViewById(R.id.tv_initials);
            tvName = itemView.findViewById(R.id.tv_name);
            tvDetails = itemView.findViewById(R.id.tv_details);
            tvViewedAt = itemView.findViewById(R.id.tv_viewed_at);
        }
    }
}
