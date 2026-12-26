package com.campus.campusmate.utils;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;

import androidx.test.ext.junit.runners.AndroidJUnit4;

import org.junit.Test;
import org.junit.runner.RunWith;

import java.io.ByteArrayOutputStream;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

/** Runs the real text recognition on drawn ID cards. */
@RunWith(AndroidJUnit4.class)
public class StudentIdReaderTest {

    @Test
    public void readsSchoolIdInEveryRotation() throws Exception {
        for (int degrees : new int[]{0, 90, 180, 270}) {
            String text = read(card(degrees, "ROMBLON STATE UNIVERSITY", "DELA CRUZ, JUAN P.", "BSIT 2023-CAJ-104"));
            assertTrue("rotated " + degrees, StudentIdMatcher.isSchoolId(text));
            assertEquals("rotated " + degrees, "2023-CAJ-104", StudentIdMatcher.findIdNumber(text));
            assertTrue("rotated " + degrees, StudentIdMatcher.hasName(text, "Juan", "Dela Cruz"));
            assertFalse("rotated " + degrees, StudentIdMatcher.hasName(text, "Maria", "Santos"));
        }
    }

    @Test
    public void refusesOtherCardsAndBlankImages() throws Exception {
        assertFalse(StudentIdMatcher.isSchoolId(read(card(0, "DRIVER'S LICENSE", "DELA CRUZ, JUAN P.", "ROMBLON"))));
        assertTrue(read(card(0)).trim().isEmpty());
    }

    private static String read(byte[] jpeg) throws InterruptedException {
        CountDownLatch done = new CountDownLatch(1);
        AtomicReference<String> result = new AtomicReference<>();
        StudentIdReader.read(jpeg, new StudentIdReader.Callback() {
            @Override
            public void onRead(String text) {
                result.set(text);
                done.countDown();
            }

            @Override
            public void onFailure() {
                done.countDown();
            }
        });
        // Generous: a refused ID takes four passes, each 10 s or more on a busy emulator.
        assertTrue("timed out", done.await(120, TimeUnit.SECONDS));
        assertNotNull("recognition failed", result.get());
        return result.get();
    }

    private static byte[] card(int degrees, String... lines) {
        Bitmap card = Bitmap.createBitmap(1200, 760, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(card);
        canvas.drawColor(Color.WHITE);
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setTextSize(64);
        for (int i = 0; i < lines.length; i++) canvas.drawText(lines[i], 80, 200 + i * 160, paint);
        Matrix turn = new Matrix();
        turn.postRotate(degrees);
        Bitmap turned = Bitmap.createBitmap(card, 0, 0, card.getWidth(), card.getHeight(), turn, true);
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        turned.compress(Bitmap.CompressFormat.JPEG, 85, out);
        return out.toByteArray();
    }
}
