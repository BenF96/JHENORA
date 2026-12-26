package com.campus.campusmate.utils;

import android.graphics.Bitmap;
import android.graphics.Rect;

import com.google.android.gms.tasks.Tasks;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.Text;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.TextRecognizer;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;

import java.io.Closeable;
import java.util.concurrent.ExecutionException;

/**
 * Tells whether an upright school ID fills the camera frame, from where its school name and ID
 * number are printed. Runs on the device. Use from one background thread.
 */
public final class StudentIdFrameDetector implements Closeable {

    // Measured on a university ID, in units of the distance between the school name and ID number.
    private static final float CARD_TOP_ABOVE_NAME = 0.2f;
    private static final float CARD_BOTTOM_BELOW_NUMBER = 1.25f;
    /** Smaller than this part of the frame, the ID is too far away for its small print. */
    private static final float MIN_CARD_HEIGHT = 0.65f;
    /** How far the ID may reach over the frame's edge; the saved photo has a margin this wide. */
    private static final float TOLERANCE = 0.03f;

    private final TextRecognizer recognizer =
            TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS);

    /** Whether {@code framed}, the part of the picture inside the frame, holds a whole school ID. */
    public boolean isFramed(Bitmap framed) throws ExecutionException, InterruptedException {
        Text text = Tasks.await(recognizer.process(InputImage.fromBitmap(framed, 0)));
        if (!StudentIdMatcher.isSchoolId(text.getText())) return false;
        // The campus address also has the school's name, so the topmost one is the heading.
        float nameY = Float.MAX_VALUE;
        float numberY = -1;
        for (Text.TextBlock block : text.getTextBlocks()) {
            for (Text.Line line : block.getLines()) {
                Rect box = line.getBoundingBox();
                if (box == null) continue;
                float y = box.exactCenterY() / framed.getHeight();
                if (StudentIdMatcher.hasSchoolName(line.getText())) nameY = Math.min(nameY, y);
                if (StudentIdMatcher.findIdNumber(line.getText()) != null) numberY = y;
            }
        }
        return isCardFramed(nameY, numberY);
    }

    /** Both positions are fractions of the frame's height, from the top. */
    static boolean isCardFramed(float nameY, float numberY) {
        float unit = numberY - nameY;
        if (unit <= 0) return false; // one is missing, or the ID is upside down
        float top = nameY - CARD_TOP_ABOVE_NAME * unit;
        float bottom = numberY + CARD_BOTTOM_BELOW_NUMBER * unit;
        return top >= -TOLERANCE && bottom <= 1 + TOLERANCE && bottom - top >= MIN_CARD_HEIGHT;
    }

    @Override
    public void close() {
        recognizer.close();
    }
}
