package com.campus.campusmate.adapters;

import android.content.Context;
import android.view.LayoutInflater;
import android.view.ViewGroup;

import androidx.annotation.NonNull;
import androidx.recyclerview.widget.RecyclerView;

import com.campus.campusmate.R;
import com.campus.campusmate.databinding.ItemArchivedPostBinding;
import com.campus.campusmate.models.ArchivedPost;
import com.campus.campusmate.utils.ArchiveDialogs;
import com.campus.campusmate.utils.DateUtils;

import java.util.ArrayList;
import java.util.List;

/** Rows of the admin Archives page: a deleted post, who deleted it and when, and its actions. */
public class ArchivedPostAdapter extends RecyclerView.Adapter<ArchivedPostAdapter.ViewHolder> {

    public interface OnArchivedPostListener {
        void onOpen(ArchivedPost post);
        void onRestore(ArchivedPost post);
        void onDeletePermanently(ArchivedPost post);
    }

    private final OnArchivedPostListener listener;
    private final List<ArchivedPost> posts = new ArrayList<>();

    public ArchivedPostAdapter(OnArchivedPostListener listener) {
        this.listener = listener;
    }

    public void submitList(List<ArchivedPost> newPosts) {
        posts.clear();
        if (newPosts != null) posts.addAll(newPosts);
        notifyDataSetChanged();
    }

    @NonNull
    @Override
    public ViewHolder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        return new ViewHolder(ItemArchivedPostBinding.inflate(
                LayoutInflater.from(parent.getContext()), parent, false));
    }

    @Override
    public void onBindViewHolder(@NonNull ViewHolder holder, int position) {
        ArchivedPost post = posts.get(position);
        ItemArchivedPostBinding b = holder.binding;
        Context context = b.getRoot().getContext();

        b.ivType.setImageResource(post.isEvent() ? R.drawable.ic_events : R.drawable.ic_announcements);
        b.tvAuthor.setText(isBlank(post.getAuthorName()) ? ""
                : context.getString(R.string.approval_history_by_author, post.getAuthorName()));
        b.tvStatus.setText(context.getString(R.string.archives_was_status,
                context.getString(ArchiveDialogs.statusLabel(post.getRestoreStatus()))));
        b.tvTitle.setText(post.getTitle());

        String by = isBlank(post.getArchivedBy())
                ? context.getString(R.string.archives_unknown_person) : post.getArchivedBy();
        b.tvDeletedBy.setText(context.getString(R.string.archives_deleted_by, by,
                post.getArchivedAt() > 0 ? DateUtils.formatDateTime(post.getArchivedAt()) : "—"));

        b.getRoot().setOnClickListener(v -> listener.onOpen(post));
        b.btnRestore.setOnClickListener(v -> listener.onRestore(post));
        b.btnDelete.setOnClickListener(v -> listener.onDeletePermanently(post));
    }

    private static boolean isBlank(String s) {
        return s == null || s.trim().isEmpty();
    }

    @Override
    public int getItemCount() {
        return posts.size();
    }

    static class ViewHolder extends RecyclerView.ViewHolder {
        final ItemArchivedPostBinding binding;

        ViewHolder(ItemArchivedPostBinding binding) {
            super(binding.getRoot());
            this.binding = binding;
        }
    }
}
