package com.campus.campusmate.adapters;

import android.content.Context;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.models.ApprovalRecord;
import com.campus.campusmate.models.AuditLog;
import com.campus.campusmate.utils.DateUtils;

import java.util.ArrayList;
import java.util.List;

/**
 * Rows of the admin Approval History: the post or account, whether it was approved or
 * rejected (with the reason), who decided, and when.
 */
public class ApprovalHistoryAdapter extends RecyclerView.Adapter<ApprovalHistoryAdapter.ViewHolder> {

    /** Tapped entry; only posts that still exist are reported. */
    public interface OnRecordClickListener {
        void onRecordClick(ApprovalRecord record);
    }

    private final Context context;
    private final List<ApprovalRecord> records = new ArrayList<>();
    private OnRecordClickListener listener;

    public ApprovalHistoryAdapter(Context context) {
        this.context = context;
    }

    public void setListener(OnRecordClickListener listener) {
        this.listener = listener;
    }

    public void submitList(List<ApprovalRecord> newRecords) {
        records.clear();
        if (newRecords != null) records.addAll(newRecords);
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public ViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View v = LayoutInflater.from(context).inflate(R.layout.item_approval_history, parent, false);
        return new ViewHolder(v);
    }

    @Override
    public void onBindViewHolder(@NonNull ViewHolder holder, int position) {
        ApprovalRecord r = records.get(position);
        AuditLog log = r.getLog();
        boolean approved = r.isApproval();
        String type = log.getTargetType() != null ? log.getTargetType() : "";

        // Decision badge
        holder.flDecision.setBackgroundResource(approved ? R.drawable.bg_status_approved : R.drawable.bg_status_rejected);
        holder.ivDecision.setImageResource(approved ? R.drawable.ic_check : R.drawable.ic_close);
        holder.ivDecision.setColorFilter(context.getColor(approved ? R.color.success : R.color.danger));
        holder.tvStatus.setText(approved ? R.string.status_approved : R.string.status_rejected);
        holder.tvStatus.setTextColor(context.getColor(approved ? R.color.success : R.color.danger));
        holder.tvStatus.setBackgroundResource(approved ? R.drawable.bg_status_approved : R.drawable.bg_status_rejected);

        // What it was
        holder.ivType.setImageResource(typeIcon(type));
        holder.tvType.setText(typeLabel(type));
        holder.tvTitle.setText(r.targetExists() ? r.getTargetName()
                : context.getString(AuditLog.TARGET_USER.equals(type)
                        ? R.string.approval_history_deleted_account : R.string.approval_history_deleted_post));
        String details = r.getTargetDetails();
        if (details != null && !details.trim().isEmpty()) {
            holder.tvTargetDetails.setVisibility(View.VISIBLE);
            holder.tvTargetDetails.setText(AuditLog.TARGET_USER.equals(type)
                    ? details : context.getString(R.string.approval_history_by_author, details));
        } else {
            holder.tvTargetDetails.setVisibility(View.GONE);
        }

        String reason = r.getRejectionReason();
        if (reason != null) {
            holder.tvReason.setVisibility(View.VISIBLE);
            holder.tvReason.setText(context.getString(R.string.approval_history_reason, reason));
        } else {
            holder.tvReason.setVisibility(View.GONE);
        }

        // Who and when
        String admin = log.getUserEmail() != null && !log.getUserEmail().trim().isEmpty()
                ? log.getUserEmail().trim() : context.getString(R.string.approval_history_unknown_admin);
        String when = log.getTimestamp() > 0 ? DateUtils.formatDateTime(log.getTimestamp()) : "";
        holder.tvDecidedBy.setText(context.getString(
                approved ? R.string.approval_history_approved_by : R.string.approval_history_rejected_by,
                admin, when));

        boolean clickable = r.targetExists() && !AuditLog.TARGET_USER.equals(type) && listener != null;
        holder.itemView.setOnClickListener(clickable ? v -> listener.onRecordClick(r) : null);
        holder.itemView.setClickable(clickable);
    }

    private static int typeIcon(String type) {
        switch (type) {
            case AuditLog.TARGET_EVENT: return R.drawable.ic_events;
            case AuditLog.TARGET_USER: return R.drawable.ic_users;
            default: return R.drawable.ic_announcements;
        }
    }

    private String typeLabel(String type) {
        switch (type) {
            case AuditLog.TARGET_EVENT: return context.getString(R.string.approval_history_type_event);
            case AuditLog.TARGET_USER: return context.getString(R.string.approval_history_type_user);
            default: return context.getString(R.string.approval_history_type_announcement);
        }
    }

    @Override
    public int getItemCount() {
        return records.size();
    }

    static class ViewHolder extends RecyclerView.ViewHolder {
        final FrameLayout flDecision;
        final ImageView ivDecision;
        final ImageView ivType;
        final TextView tvType;
        final TextView tvStatus;
        final TextView tvTitle;
        final TextView tvTargetDetails;
        final TextView tvReason;
        final TextView tvDecidedBy;

        ViewHolder(@NonNull View itemView) {
            super(itemView);
            flDecision = itemView.findViewById(R.id.fl_decision);
            ivDecision = itemView.findViewById(R.id.iv_decision);
            ivType = itemView.findViewById(R.id.iv_type);
            tvType = itemView.findViewById(R.id.tv_type);
            tvStatus = itemView.findViewById(R.id.tv_status);
            tvTitle = itemView.findViewById(R.id.tv_title);
            tvTargetDetails = itemView.findViewById(R.id.tv_target_details);
            tvReason = itemView.findViewById(R.id.tv_reason);
            tvDecidedBy = itemView.findViewById(R.id.tv_decided_by);
        }
    }
}
