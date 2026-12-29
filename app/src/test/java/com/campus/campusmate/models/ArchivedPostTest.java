package com.campus.campusmate.models;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import com.google.gson.FieldNamingPolicy;
import com.google.gson.Gson;
import com.google.gson.GsonBuilder;

import org.junit.Test;

public class ArchivedPostTest {

    private final Gson gson = new GsonBuilder()
            .setFieldNamingPolicy(FieldNamingPolicy.LOWER_CASE_WITH_UNDERSCORES).create();

    @Test
    public void restoresToTheStatusItHad() {
        Announcement a = gson.fromJson("{\"id\":\"1\",\"title\":\"T\",\"status\":\"archived\","
                + "\"archived_from_status\":\"approved\",\"archived_at\":5,\"archived_by\":\"Ana\"}", Announcement.class);
        ArchivedPost post = ArchivedPost.from(a);
        assertTrue(a.isArchived());
        assertFalse(post.isEvent());
        assertEquals("approved", post.getRestoreStatus());
        assertEquals("Ana", post.getArchivedBy());
        assertEquals(5, post.getArchivedAt());
    }

    @Test
    public void unknownPreviousStatusGoesBackToPending() {
        Event e = gson.fromJson("{\"status\":\"archived\",\"archived_at\":null}", Event.class);
        assertTrue(ArchivedPost.from(e).isEvent());
        assertEquals("pending", ArchivedPost.from(e).getRestoreStatus());
    }

    @Test
    public void restoreIsNotANewApprovalUntilTheNextChange() {
        Event e = gson.fromJson("{\"status\":\"approved\",\"restored_at\":9,\"updated_at\":9}", Event.class);
        assertTrue(e.wasJustRestored());
        e.setUpdatedAt(10);
        assertFalse(e.wasJustRestored());
        assertFalse(new Event().wasJustRestored());
    }
}
