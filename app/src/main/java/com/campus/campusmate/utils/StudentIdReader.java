package com.campus.campusmate.utils;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Handler;
import android.os.Looper;

import com.google.android.gms.tasks.Tasks;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.TextRecognizer;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;

import java.io.IOException;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import timber.log.Timber;

/**
 * Reads the text printed on a school ID. Runs entirely on the device with a model bundled in the
 * app, so it works offline and the ID isn't sent anywhere. The text is personal data: never log it.
 */
public final class StudentIdReader {

    /** Receives the outcome on the main thread. */
    public interface Callback {
        /** @param text the text found; empty if there was none */
        void onRead(String text);

        /** The check itself could not run. */
        void onFailure();
    }

    /** Upright first; the others are for an ID that was photographed or scanned sideways. */
    private static final int[] ROTATIONS = {0, 90, 270, 180};

    private static final ExecutorService executor = Executors.newSingleThreadExecutor();
    private static final Handler mainHandler = new Handler(Looper.getMainLooper());

    private StudentIdReader() {}

    /** Reads {@code jpeg}, turning it until the school and ID number can be read. */
    public static void read(byte[] jpeg, Callback callback) {
        executor.execute(() -> {
            String text = null;
            try {
                text = recognize(jpeg);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            } catch (IOException | ExecutionException | RuntimeException | OutOfMemoryError e) {
                Timber.e(e, "Could not read the school ID");
            }
            String result = text;
            mainHandler.post(() -> {
                if (result != null) callback.onRead(result);
                else callback.onFailure();
            });
        });
    }

    private static String recognize(byte[] jpeg)
            throws IOException, ExecutionException, InterruptedException {
        Bitmap bitmap = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.length);
        if (bitmap == null) throw new IOException("Not an image");
        try (TextRecognizer recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)) {
            String best = "";
            for (int rotation : ROTATIONS) {
                String text = Tasks.await(recognizer.process(InputImage.fromBitmap(bitmap, rotation))).getText();
                if (StudentIdMatcher.isSchoolId(text) && StudentIdMatcher.findIdNumber(text) != null) return text;
                if (text.length() > best.length()) best = text;
            }
            return best;
        } finally {
            bitmap.recycle();
        }
    }
}
