package com.campus.campusmate.utils;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class StudentIdMatcherTest {

    private static final String ID = "Republic of the Philippines\nROMBLON STATE UNIVERSITY\n"
            + "Cajidiocan Campus\nDELA CRUZ, JUAN CARLOS P.\nBSIT\n2023-CAJ-104";

    @Test
    public void recognizesSchool() {
        assertTrue(StudentIdMatcher.isSchoolId(ID));
        assertTrue(StudentIdMatcher.isSchoolId("R0MBL0N STATE UNIVERSlTY"));
    }

    @Test
    public void rejectsOtherDocuments() {
        assertFalse(StudentIdMatcher.isSchoolId(""));
        assertFalse(StudentIdMatcher.isSchoolId(null));
        assertFalse(StudentIdMatcher.isSchoolId("Driver's License\nCruz, Juan\nCajidiocan, Romblon"));
        assertFalse(StudentIdMatcher.isSchoolId("Aklan State University"));
    }

    @Test
    public void findsIdNumber() {
        assertEquals("2023-CAJ-104", StudentIdMatcher.findIdNumber(ID));
        assertEquals("2023-CAJ-104", StudentIdMatcher.findIdNumber("Student 2023 - CAJ - 104 No."));
        assertEquals("2023-CAJ-104", StudentIdMatcher.findIdNumber("2O23-CAJ-1O4")); // letter O for zero
        assertEquals("2023-CAJ-104", StudentIdMatcher.findIdNumber("2023\u2013caj\u2013l04")); // long dashes, l for 1
    }

    @Test
    public void rejectsOtherNumbers() {
        assertNull(StudentIdMatcher.findIdNumber(null));
        assertNull(StudentIdMatcher.findIdNumber("2023-10458"));
        assertNull(StudentIdMatcher.findIdNumber("2023-ODI-104"));
        assertNull(StudentIdMatcher.findIdNumber("2023-CAJ-10"));
        assertNull(StudentIdMatcher.findIdNumber("2023-CAJ-1045"));
        assertNull(StudentIdMatcher.findIdNumber("1923-CAJ-104"));
        assertNull(StudentIdMatcher.findIdNumber("2001 CAJIDIOCAN CAMPUS"));
    }

    @Test
    public void normalizesTypedIdNumber() {
        assertEquals("2023-CAJ-104", StudentIdMatcher.normalizeIdNumber("2023-CAJ-104"));
        assertEquals("2023-CAJ-104", StudentIdMatcher.normalizeIdNumber(" 2023caj104 "));
        assertEquals("2023-CAJ-104", StudentIdMatcher.normalizeIdNumber("2023 \u2013 Caj \u2013 104"));
    }

    @Test
    public void rejectsBadTypedIdNumber() {
        assertNull(StudentIdMatcher.normalizeIdNumber(null));
        assertNull(StudentIdMatcher.normalizeIdNumber(""));
        assertNull(StudentIdMatcher.normalizeIdNumber("2023-CAJ-10"));
        assertNull(StudentIdMatcher.normalizeIdNumber("2023-CAJ-1045"));
        assertNull(StudentIdMatcher.normalizeIdNumber("2023-ODI-104"));
        assertNull(StudentIdMatcher.normalizeIdNumber("1923-CAJ-104"));
        assertNull(StudentIdMatcher.normalizeIdNumber("2O23-CAJ-104")); // letter O
    }

    @Test
    public void matchesName() {
        assertTrue(StudentIdMatcher.hasName(ID, "Juan Carlos", "Dela Cruz"));
        assertTrue(StudentIdMatcher.hasName(ID, "juan", "delacruz"));
        assertTrue(StudentIdMatcher.hasName(ID, "Juan", "Dela Cruz Jr."));
        assertTrue(StudentIdMatcher.hasName("MA. TERESA PENA", "Maria Teresa", "Peña"));
        assertTrue(StudentIdMatcher.hasName("JOSE V1LLANUEVA", "José", "Villanueva"));
        assertTrue(StudentIdMatcher.hasName("ANA SANT0S-REYE5", "Ana", "Santos-Reyes"));
    }

    @Test
    public void rejectsOtherNames() {
        assertFalse(StudentIdMatcher.hasName(ID, "Pedro", "Dela Cruz"));
        assertFalse(StudentIdMatcher.hasName(ID, "Juan", "Santos"));
        assertFalse(StudentIdMatcher.hasName(ID, "Juan", "Dela Rosa"));
        assertFalse(StudentIdMatcher.hasName(ID, "Pedro P.", "Dela Cruz")); // initial only
        assertFalse(StudentIdMatcher.hasName(ID, "Juan", "Cam")); // only inside "Campus"
        assertFalse(StudentIdMatcher.hasName(ID, "", ""));
        assertFalse(StudentIdMatcher.hasName(null, "Juan", "Cruz"));
    }
}
