package com.campus.campusmate.utils;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class StudentIdFrameDetectorTest {

    @Test
    public void acceptsWholeCard() {
        assertTrue(StudentIdFrameDetector.isCardFramed(0.14f, 0.52f)); // fills the frame
        assertTrue(StudentIdFrameDetector.isCardFramed(0.20f, 0.50f)); // a little smaller
    }

    @Test
    public void rejectsBadlyPlacedCard() {
        assertFalse(StudentIdFrameDetector.isCardFramed(0.35f, 0.73f)); // bottom cut off
        assertFalse(StudentIdFrameDetector.isCardFramed(0.01f, 0.39f)); // top cut off
        assertFalse(StudentIdFrameDetector.isCardFramed(0.05f, 0.60f)); // too close
        assertFalse(StudentIdFrameDetector.isCardFramed(0.35f, 0.50f)); // too far away
        assertFalse(StudentIdFrameDetector.isCardFramed(0.60f, 0.25f)); // upside down
        assertFalse(StudentIdFrameDetector.isCardFramed(Float.MAX_VALUE, 0.5f)); // no school name
        assertFalse(StudentIdFrameDetector.isCardFramed(0.14f, -1)); // no number
    }
}
